package com.vybe.music.vybe_music.audio

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ContentResolver
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import java.util.concurrent.Executors
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.audio.DefaultAudioSink
import androidx.media3.exoplayer.audio.TeeAudioProcessor
import androidx.media3.session.DefaultMediaNotificationProvider
import androidx.media3.session.LibraryResult
import androidx.media3.session.MediaLibraryService
import androidx.media3.session.MediaSession
import androidx.media3.session.SessionCommand
import androidx.media3.session.SessionResult
import com.google.common.collect.ImmutableList
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture
import com.vybe.music.vybe_music.MainActivity
import com.vybe.music.vybe_music.widget.VybeWidgetProvider
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/**
 * Shared in-process bridge letting Flutter observe MusicService state & PCM stream
 * directly without duplicating ExoPlayer instances.
 */
object VybePlaybackRuntime {
    val audioBufferSink = VybeAudioBufferSink()
    val effectController = AudioEffectController()

    @Volatile
    var activeService: MusicService? = null

    @Volatile
    var isAudioPlaying: Boolean = false

    @Volatile
    var stateListener: ((Map<String, Any?>) -> Unit)? = null

    @Volatile
    private var trackerInstance: UsageTracker? = null

    fun usageTracker(context: Context): UsageTracker {
        return trackerInstance ?: synchronized(this) {
            trackerInstance ?: UsageTracker(context.applicationContext).also { trackerInstance = it }
        }
    }

    fun notifyState(state: Map<String, Any?>) {
        stateListener?.invoke(state)
    }
}

/**
 * Production Android Media3 MediaLibraryService providing background playback,
 * lock-screen metadata/controls, media notification, Bluetooth/headphone controls,
 * audio focus, gapless transitions, optional crossfade, sleep timer, and audio effects.
 */
@OptIn(UnstableApi::class)
class MusicService : MediaLibraryService() {

    companion object {
        const val CHANNEL_ID = "vybe_playback_v2"
        const val OLD_CHANNEL_ID = "vybe_playback_channel"
        const val NOTIFICATION_ID = 7001

        const val CMD_SET_CROSSFADE = "com.vybe.music.CMD_SET_CROSSFADE"
        const val CMD_SET_SLEEP_TIMER = "com.vybe.music.CMD_SET_SLEEP_TIMER"
        const val CMD_GET_STATE = "com.vybe.music.CMD_GET_STATE"
    }

    private lateinit var player: ExoPlayer
    private var secondaryPlayer: ExoPlayer? = null
    private var mediaLibrarySession: MediaLibrarySession? = null

    private val mainHandler = Handler(Looper.getMainLooper())
    private val artworkExecutor = Executors.newSingleThreadExecutor()
    private val trackAlbumIdMap = mutableMapOf<Long, Long?>()
    private var lastArtworkLoadedId: Long? = null
    private var crossfadeSeconds: Int = 0
    private var isCrossfading: Boolean = false
    private var crossfadeStartTimeMs: Long = 0L

    private var sleepTimerEndTimeMs: Long = 0L
    private var sleepAfterCurrentTrack: Boolean = false
    private var lastWidgetKey: String = ""
    private var usageTickCounter: Int = 0
    private var lastCountedTrackId: String? = null

    private val progressTicker = object : Runnable {
        override fun run() {
            checkSleepTimer()
            checkCrossfadeProgress()
            usageTickCounter++
            if (usageTickCounter >= 40) {
                usageTickCounter = 0
                VybePlaybackRuntime.usageTracker(applicationContext).onPlaybackTick()
            }
            emitPlaybackState(errorMessage = null, failedSongId = null)
            if (player.isPlaying) {
                mainHandler.postDelayed(this, 250L)
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        VybePlaybackRuntime.activeService = this
        ensureNotificationChannel()

        player = buildExoPlayer()
        attachPlayerListeners(player)
        VybePlaybackRuntime.effectController.bindToSession(player.audioSessionId)
        VybePlaybackRuntime.audioBufferSink.onFormatChanged = { _, _ ->
            mainHandler.post { emitPlaybackState(null, null) }
        }

        val notificationProvider = DefaultMediaNotificationProvider.Builder(this)
            .setChannelId(CHANNEL_ID)
            .setNotificationId(NOTIFICATION_ID)
            .build()
        setMediaNotificationProvider(notificationProvider)

        val sessionIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        mediaLibrarySession = MediaLibrarySession.Builder(this, player, LibrarySessionCallback())
            .setSessionActivity(sessionIntent)
            .build()
    }

    private fun buildExoPlayer(): ExoPlayer {
        val renderersFactory = object : DefaultRenderersFactory(this) {
            override fun buildAudioSink(
                context: Context,
                enableFloatOutput: Boolean,
                enableAudioTrackPlaybackParams: Boolean
            ): AudioSink {
                return DefaultAudioSink.Builder(context)
                    .setEnableFloatOutput(enableFloatOutput)
                    .setEnableAudioTrackPlaybackParams(enableAudioTrackPlaybackParams)
                    .setAudioProcessors(arrayOf(TeeAudioProcessor(VybePlaybackRuntime.audioBufferSink)))
                    .build()
            }
        }

        val audioAttributes = AudioAttributes.Builder()
            .setUsage(C.USAGE_MEDIA)
            .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
            .build()

        return ExoPlayer.Builder(this, renderersFactory)
            .setAudioAttributes(audioAttributes, true)
            .setHandleAudioBecomingNoisy(true)
            .setWakeMode(C.WAKE_MODE_LOCAL)
            .build()
    }

    private fun attachPlayerListeners(target: ExoPlayer) {
        target.addListener(playerListener)
    }

    private val playerListener = object : Player.Listener {
        override fun onIsPlayingChanged(isPlaying: Boolean) {
            VybePlaybackRuntime.isAudioPlaying = isPlaying
            VybePlaybackRuntime.usageTracker(applicationContext).onPlaybackStateChanged(isPlaying)
            if (isPlaying) {
                val id = player.currentMediaItem?.mediaId
                if (id != null && id != lastCountedTrackId) {
                    lastCountedTrackId = id
                    VybePlaybackRuntime.usageTracker(applicationContext).recordSongStarted()
                }
            }
            mainHandler.removeCallbacks(progressTicker)
            if (isPlaying) {
                mainHandler.post(progressTicker)
            }
            emitPlaybackState(null, null)
        }

        override fun onPlaybackStateChanged(playbackState: Int) {
            if (playbackState == Player.STATE_ENDED && sleepAfterCurrentTrack) {
                sleepAfterCurrentTrack = false
                sleepTimerEndTimeMs = 0L
                player.pause()
            }
            emitPlaybackState(null, null)
        }

        override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
            if (sleepAfterCurrentTrack && reason == Player.MEDIA_ITEM_TRANSITION_REASON_AUTO) {
                sleepAfterCurrentTrack = false
                sleepTimerEndTimeMs = 0L
                player.pause()
            }
            val newId = mediaItem?.mediaId
            if (player.isPlaying && newId != null && newId != lastCountedTrackId) {
                lastCountedTrackId = newId
                VybePlaybackRuntime.usageTracker(applicationContext).recordSongStarted()
            }
            loadCurrentTrackArtwork()
            emitPlaybackState(null, null)
        }

        override fun onAudioSessionIdChanged(audioSessionId: Int) {
            VybePlaybackRuntime.effectController.bindToSession(audioSessionId)
            emitPlaybackState(null, null)
        }

        override fun onPlaybackParametersChanged(playbackParameters: PlaybackParameters) {
            emitPlaybackState(null, null)
        }

        override fun onShuffleModeEnabledChanged(shuffleModeEnabled: Boolean) {
            emitPlaybackState(null, null)
        }

        override fun onRepeatModeChanged(repeatMode: Int) {
            emitPlaybackState(null, null)
        }

        override fun onPlayerError(error: PlaybackException) {
            val failedId = player.currentMediaItem?.mediaId?.toLongOrNull()
            val message = error.localizedMessage ?: "Unable to play this audio file."
            emitPlaybackState(errorMessage = message, failedSongId = failedId)
            // Recover gracefully by skipping to next track if available.
            if (player.hasNextMediaItem()) {
                player.seekToNextMediaItem()
                player.prepare()
                player.play()
            }
        }
    }

    // --- Commands invoked from Flutter bridge ---

    fun setQueueAndPlay(
        tracks: List<Map<String, Any?>>,
        startIndex: Int,
        startPositionMs: Long,
        autoPlay: Boolean
    ) {
        cancelCrossfade()
        val mediaItems = tracks.mapNotNull(::mapToMediaItem)
        if (mediaItems.isEmpty()) return

        val safeIndex = startIndex.coerceIn(0, mediaItems.lastIndex)
        lastArtworkLoadedId = null
        player.setMediaItems(mediaItems, safeIndex, startPositionMs.coerceAtLeast(0L))
        player.prepare()
        if (autoPlay) {
            player.play()
        }
        loadCurrentTrackArtwork()
        emitPlaybackState(null, null)
    }

    fun play() {
        if (player.playbackState == Player.STATE_IDLE && player.mediaItemCount > 0) {
            player.prepare()
        }
        player.play()
    }

    fun pause() {
        cancelCrossfade()
        player.pause()
    }

    fun seekTo(positionMs: Long) {
        player.seekTo(positionMs.coerceAtLeast(0L))
        emitPlaybackState(null, null)
    }

    fun skipNext() {
        cancelCrossfade()
        if (player.hasNextMediaItem()) {
            player.seekToNextMediaItem()
            player.prepare()
            player.play()
        }
    }

    fun skipPrevious() {
        cancelCrossfade()
        if (player.currentPosition > 3000L) {
            player.seekTo(0L)
        } else if (player.hasPreviousMediaItem()) {
            player.seekToPreviousMediaItem()
            player.prepare()
            player.play()
        } else {
            player.seekTo(0L)
        }
    }

    fun skipToIndex(index: Int) {
        cancelCrossfade()
        if (index in 0 until player.mediaItemCount) {
            player.seekToDefaultPosition(index)
            player.prepare()
            player.play()
        }
    }

    fun setShuffle(enabled: Boolean) {
        player.shuffleModeEnabled = enabled
        emitPlaybackState(null, null)
    }

    fun setRepeatModeString(mode: String) {
        player.repeatMode = when (mode) {
            "one" -> Player.REPEAT_MODE_ONE
            "all" -> Player.REPEAT_MODE_ALL
            else -> Player.REPEAT_MODE_OFF
        }
        emitPlaybackState(null, null)
    }

    fun setPlaybackSpeed(speed: Float) {
        val clamped = speed.coerceIn(0.5f, 2.0f)
        player.playbackParameters = PlaybackParameters(clamped)
        emitPlaybackState(null, null)
    }

    fun addTrackNext(track: Map<String, Any?>) {
        val item = mapToMediaItem(track) ?: return
        val insertIdx = (player.currentMediaItemIndex + 1).coerceAtMost(player.mediaItemCount)
        player.addMediaItem(insertIdx, item)
        emitPlaybackState(null, null)
    }

    fun addTrackToEnd(track: Map<String, Any?>) {
        val item = mapToMediaItem(track) ?: return
        player.addMediaItem(item)
        emitPlaybackState(null, null)
    }

    fun removeFromQueue(index: Int) {
        if (index in 0 until player.mediaItemCount) {
            player.removeMediaItem(index)
            emitPlaybackState(null, null)
        }
    }

    fun moveQueueItem(oldIndex: Int, newIndex: Int) {
        if (oldIndex in 0 until player.mediaItemCount &&
            newIndex in 0 until player.mediaItemCount &&
            oldIndex != newIndex
        ) {
            player.moveMediaItem(oldIndex, newIndex)
            emitPlaybackState(null, null)
        }
    }

    fun setCrossfadeSeconds(seconds: Int) {
        crossfadeSeconds = seconds.coerceIn(0, 8)
        if (crossfadeSeconds == 0) cancelCrossfade()
        emitPlaybackState(null, null)
    }

    fun setSleepTimer(minutes: Int, endOfTrack: Boolean) {
        sleepAfterCurrentTrack = endOfTrack
        sleepTimerEndTimeMs = if (!endOfTrack && minutes > 0) {
            System.currentTimeMillis() + minutes * 60_000L
        } else {
            0L
        }
        mainHandler.removeCallbacks(progressTicker)
        if (player.isPlaying || sleepTimerEndTimeMs > 0L) {
            mainHandler.post(progressTicker)
        }
        emitPlaybackState(null, null)
    }

    fun cancelSleepTimer() {
        sleepAfterCurrentTrack = false
        sleepTimerEndTimeMs = 0L
        player.volume = 1.0f
        emitPlaybackState(null, null)
    }

    fun currentStateMap(): Map<String, Any?> {
        return buildStateMap(null, null)
    }

    // --- Crossfade & Sleep Timer Helpers ---

    private fun checkSleepTimer() {
        if (sleepTimerEndTimeMs <= 0L) return
        val remaining = sleepTimerEndTimeMs - System.currentTimeMillis()
        if (remaining <= 0L) {
            sleepTimerEndTimeMs = 0L
            player.pause()
            player.volume = 1.0f
        } else if (remaining <= 3000L && player.isPlaying) {
            player.volume = (remaining / 3000f).coerceIn(0.05f, 1.0f)
        }
    }

    private fun checkCrossfadeProgress() {
        if (crossfadeSeconds <= 0 ||
            !player.isPlaying ||
            player.repeatMode == Player.REPEAT_MODE_ONE ||
            !player.hasNextMediaItem()
        ) {
            return
        }

        val duration = player.duration
        if (duration <= 0L || duration == C.TIME_UNSET) return
        val remaining = duration - player.currentPosition
        val fadeDurationMs = crossfadeSeconds * 1000L

        if (!isCrossfading && remaining in 1..fadeDurationMs) {
            startCrossfade()
        } else if (isCrossfading) {
            val elapsed = System.currentTimeMillis() - crossfadeStartTimeMs
            val progress = (elapsed.toFloat() / fadeDurationMs.toFloat()).coerceIn(0f, 1f)
            val angle = progress * (PI / 2.0)
            player.volume = cos(angle).toFloat().coerceIn(0f, 1f)
            secondaryPlayer?.volume = sin(angle).toFloat().coerceIn(0f, 1f)

            if (progress >= 1f) {
                completeCrossfade()
            }
        }
    }

    private fun startCrossfade() {
        val nextIndex = player.nextMediaItemIndex
        if (nextIndex == C.INDEX_UNSET || nextIndex !in 0 until player.mediaItemCount) return

        val remainingItems = mutableListOf<MediaItem>()
        for (i in 0 until player.mediaItemCount) {
            remainingItems.add(player.getMediaItemAt(i))
        }

        val nextExo = buildExoPlayer().apply {
            setMediaItems(remainingItems, nextIndex, 0L)
            shuffleModeEnabled = player.shuffleModeEnabled
            repeatMode = player.repeatMode
            playbackParameters = player.playbackParameters
            volume = 0f
            prepare()
            play()
        }

        secondaryPlayer = nextExo
        isCrossfading = true
        crossfadeStartTimeMs = System.currentTimeMillis()
    }

    private fun completeCrossfade() {
        val nextExo = secondaryPlayer ?: return
        secondaryPlayer = null
        isCrossfading = false

        val oldExo = player
        oldExo.removeListener(playerListener)
        oldExo.stop()
        oldExo.release()

        nextExo.volume = 1.0f
        nextExo.addListener(playerListener)
        player = nextExo
        mediaLibrarySession?.player = nextExo
        VybePlaybackRuntime.effectController.bindToSession(nextExo.audioSessionId)
        emitPlaybackState(null, null)
    }

    private fun cancelCrossfade() {
        if (!isCrossfading && secondaryPlayer == null) return
        isCrossfading = false
        secondaryPlayer?.release()
        secondaryPlayer = null
        player.volume = 1.0f
    }

    private fun isAllowedMediaUri(uri: Uri): Boolean {
        return uri.scheme == ContentResolver.SCHEME_CONTENT &&
            uri.authority == MediaStore.AUTHORITY
    }

    private fun mapToMediaItem(raw: Map<String, Any?>): MediaItem? {
        val id = (raw["id"] as? Number)?.toLong() ?: return null
        val uriString = raw["contentUri"] as? String ?: return null
        val parsedUri = Uri.parse(uriString)
        if (!isAllowedMediaUri(parsedUri)) return null

        val title = raw["title"] as? String ?: "Untitled"
        val artist = raw["artist"] as? String ?: "Unknown Artist"
        val album = raw["album"] as? String ?: "Unknown Album"
        val albumId = (raw["albumId"] as? Number)?.toLong()
        trackAlbumIdMap[id] = albumId

        val artUri = albumId?.let {
            ContentUris.withAppendedId(
                Uri.parse("content://media/external/audio/albumart"),
                it
            )
        }

        val metadata = MediaMetadata.Builder()
            .setTitle(title)
            .setArtist(artist)
            .setAlbumTitle(album)
            .setArtworkUri(artUri)
            .setIsBrowsable(false)
            .setIsPlayable(true)
            .build()

        return MediaItem.Builder()
            .setMediaId(id.toString())
            .setUri(parsedUri)
            .setMediaMetadata(metadata)
            .build()
    }

    fun currentTrackTitleOrDefault(): String =
        player.currentMediaItem?.mediaMetadata?.title?.toString() ?: "VYBE Offline Music"

    fun currentTrackArtistOrDefault(): String =
        player.currentMediaItem?.mediaMetadata?.artist?.toString() ?: "Tap to open player"

    private fun emitPlaybackState(errorMessage: String?, failedSongId: Long?) {
        VybePlaybackRuntime.notifyState(buildStateMap(errorMessage, failedSongId))
        val title = currentTrackTitleOrDefault()
        val artist = currentTrackArtistOrDefault()
        val widgetKey = "$title|$artist|${player.isPlaying}"
        if (widgetKey != lastWidgetKey) {
            lastWidgetKey = widgetKey
            VybeWidgetProvider.updateAll(applicationContext, title, artist, player.isPlaying)
        }
    }

    private fun buildStateMap(errorMessage: String?, failedSongId: Long?): Map<String, Any?> {
        val queueIds = mutableListOf<Long>()
        for (i in 0 until player.mediaItemCount) {
            player.getMediaItemAt(i).mediaId.toLongOrNull()?.let { queueIds.add(it) }
        }
        val currentId = player.currentMediaItem?.mediaId?.toLongOrNull()
        val repeatStr = when (player.repeatMode) {
            Player.REPEAT_MODE_ONE -> "one"
            Player.REPEAT_MODE_ALL -> "all"
            else -> "off"
        }
        val sleepRemainingMs = if (sleepTimerEndTimeMs > 0L) {
            (sleepTimerEndTimeMs - System.currentTimeMillis()).coerceAtLeast(0L)
        } else {
            0L
        }

        return mapOf(
            "isPlaying" to player.isPlaying,
            "playbackState" to player.playbackState,
            "currentSongId" to currentId,
            "queueSongIds" to queueIds,
            "queueIndex" to player.currentMediaItemIndex,
            "positionMs" to player.currentPosition.coerceAtLeast(0L),
            "durationMs" to if (player.duration == C.TIME_UNSET) 0L else player.duration.coerceAtLeast(0L),
            "shuffleEnabled" to player.shuffleModeEnabled,
            "repeatMode" to repeatStr,
            "playbackSpeed" to player.playbackParameters.speed.toDouble(),
            "crossfadeSeconds" to crossfadeSeconds,
            "sleepTimerRemainingMs" to sleepRemainingMs,
            "sleepAfterCurrentTrack" to sleepAfterCurrentTrack,
            "audioSessionId" to player.audioSessionId,
            "sampleRate" to VybePlaybackRuntime.audioBufferSink.sampleRateHz,
            "channelCount" to VybePlaybackRuntime.audioBufferSink.channelCount,
            "eqState" to VybePlaybackRuntime.effectController.toMap(),
            "errorMessage" to errorMessage,
            "failedSongId" to failedSongId
        )
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java)
            manager?.deleteNotificationChannel(OLD_CHANNEL_ID)
            if (manager?.getNotificationChannel(CHANNEL_ID) == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "VYBE Playback",
                    NotificationManager.IMPORTANCE_LOW
                ).apply {
                    description = "Offline music playback & lock-screen media controls"
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                    setSound(null, null)
                    setShowBadge(false)
                }
                manager?.createNotificationChannel(channel)
            }
        }
    }

    private fun loadCurrentTrackArtwork() {
        val currentIndex = player.currentMediaItemIndex
        val currentItem = player.currentMediaItem ?: return
        val songId = currentItem.mediaId.toLongOrNull() ?: return
        if (songId == lastArtworkLoadedId || currentItem.mediaMetadata.artworkData != null) {
            return
        }
        lastArtworkLoadedId = songId
        val albumId = trackAlbumIdMap[songId]

        artworkExecutor.execute {
            val bytes = MediaStoreScanner.loadAlbumArt(applicationContext, songId, albumId)
            if (bytes != null && bytes.isNotEmpty()) {
                mainHandler.post {
                    if (currentIndex in 0 until player.mediaItemCount) {
                        val item = player.getMediaItemAt(currentIndex)
                        if (item.mediaId == songId.toString() && item.mediaMetadata.artworkData == null) {
                            val updatedMeta = item.mediaMetadata.buildUpon()
                                .setArtworkData(bytes, MediaMetadata.PICTURE_TYPE_FRONT_COVER)
                                .build()
                            player.replaceMediaItem(
                                currentIndex,
                                item.buildUpon().setMediaMetadata(updatedMeta).build()
                            )
                        }
                    }
                }
            }
        }
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaLibrarySession? {
        return mediaLibrarySession
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        val sessionPlayer = mediaLibrarySession?.player
        if (sessionPlayer == null || !sessionPlayer.playWhenReady || sessionPlayer.mediaItemCount == 0) {
            stopSelf()
        }
    }

    override fun onDestroy() {
        mainHandler.removeCallbacks(progressTicker)
        VybePlaybackRuntime.usageTracker(applicationContext).onPlaybackStateChanged(false)
        artworkExecutor.shutdownNow()
        cancelCrossfade()
        VybePlaybackRuntime.effectController.release()
        VybePlaybackRuntime.activeService = null
        mediaLibrarySession?.run {
            player.release()
            release()
        }
        mediaLibrarySession = null
        super.onDestroy()
    }

    private inner class LibrarySessionCallback : MediaLibrarySession.Callback {
        override fun onConnect(
            session: MediaSession,
            controller: MediaSession.ControllerInfo
        ): MediaSession.ConnectionResult {
            return MediaSession.ConnectionResult.AcceptedResultBuilder(session)
                .setAvailableSessionCommands(
                    MediaSession.ConnectionResult.DEFAULT_SESSION_AND_LIBRARY_COMMANDS
                )
                .build()
        }

        override fun onCustomCommand(
            session: MediaSession,
            controller: MediaSession.ControllerInfo,
            customCommand: SessionCommand,
            args: Bundle
        ): ListenableFuture<SessionResult> {
            return Futures.immediateFuture(
                SessionResult(SessionResult.RESULT_ERROR_NOT_SUPPORTED)
            )
        }

        override fun onGetLibraryRoot(
            session: MediaLibrarySession,
            browser: MediaSession.ControllerInfo,
            params: LibraryParams?
        ): ListenableFuture<LibraryResult<MediaItem>> {
            val rootItem = MediaItem.Builder()
                .setMediaId("vybe_root")
                .setMediaMetadata(
                    MediaMetadata.Builder()
                        .setTitle("VYBE Library")
                        .setIsBrowsable(true)
                        .setIsPlayable(false)
                        .build()
                )
                .build()
            return Futures.immediateFuture(LibraryResult.ofItem(rootItem, params))
        }

        override fun onGetChildren(
            session: MediaLibrarySession,
            browser: MediaSession.ControllerInfo,
            parentId: String,
            page: Int,
            pageSize: Int,
            params: LibraryParams?
        ): ListenableFuture<LibraryResult<ImmutableList<MediaItem>>> {
            val safeSize = pageSize.coerceIn(1, 200)
            val allTracks by lazy { MediaStoreScanner.scanLocalAudio(applicationContext) }
            val items = when {
                parentId == "vybe_root" -> listOf(
                    browsableNode("vybe_songs", "All Songs"),
                    browsableNode("vybe_recent", "Recently Added"),
                    browsableNode("vybe_albums", "Albums"),
                    browsableNode("vybe_artists", "Artists")
                )
                parentId == "vybe_songs" -> allTracks
                    .drop(page * safeSize)
                    .take(safeSize)
                    .mapNotNull(::mapToMediaItem)
                parentId == "vybe_recent" -> allTracks
                    .sortedByDescending { (it["dateAdded"] as? Number)?.toLong() ?: 0L }
                    .drop(page * safeSize)
                    .take(safeSize)
                    .mapNotNull(::mapToMediaItem)
                parentId == "vybe_albums" -> allTracks
                    .mapNotNull { it["album"] as? String }
                    .distinct()
                    .sorted()
                    .drop(page * safeSize)
                    .take(safeSize)
                    .map { browsableNode("album:$it", it) }
                parentId == "vybe_artists" -> allTracks
                    .mapNotNull { it["artist"] as? String }
                    .distinct()
                    .sorted()
                    .drop(page * safeSize)
                    .take(safeSize)
                    .map { browsableNode("artist:$it", it) }
                parentId.startsWith("album:") -> {
                    val album = parentId.removePrefix("album:")
                    allTracks.filter { it["album"] == album }
                        .drop(page * safeSize)
                        .take(safeSize)
                        .mapNotNull(::mapToMediaItem)
                }
                parentId.startsWith("artist:") -> {
                    val artist = parentId.removePrefix("artist:")
                    allTracks.filter { it["artist"] == artist }
                        .drop(page * safeSize)
                        .take(safeSize)
                        .mapNotNull(::mapToMediaItem)
                }
                else -> emptyList()
            }
            return Futures.immediateFuture(LibraryResult.ofItemList(ImmutableList.copyOf(items), params))
        }

        override fun onGetItem(
            session: MediaLibrarySession,
            browser: MediaSession.ControllerInfo,
            mediaId: String
        ): ListenableFuture<LibraryResult<MediaItem>> {
            val found = MediaStoreScanner.scanLocalAudio(applicationContext)
                .firstOrNull { (it["id"] as? Number)?.toString() == mediaId }
                ?.let(::mapToMediaItem)
            return if (found != null) {
                Futures.immediateFuture(LibraryResult.ofItem(found, null))
            } else {
                Futures.immediateFuture(LibraryResult.ofError(LibraryResult.RESULT_ERROR_BAD_VALUE))
            }
        }

        override fun onSearch(
            session: MediaLibrarySession,
            browser: MediaSession.ControllerInfo,
            query: String,
            params: LibraryParams?
        ): ListenableFuture<LibraryResult<Void>> {
            val count = MediaStoreScanner.scanLocalAudio(applicationContext).count {
                val q = query.lowercase()
                (it["title"] as? String)?.lowercase()?.contains(q) == true ||
                    (it["artist"] as? String)?.lowercase()?.contains(q) == true
            }
            session.notifySearchResultChanged(browser, query, count, params)
            return Futures.immediateFuture(LibraryResult.ofVoid(params))
        }

        override fun onGetSearchResult(
            session: MediaLibrarySession,
            browser: MediaSession.ControllerInfo,
            query: String,
            page: Int,
            pageSize: Int,
            params: LibraryParams?
        ): ListenableFuture<LibraryResult<ImmutableList<MediaItem>>> {
            val q = query.lowercase()
            val items = MediaStoreScanner.scanLocalAudio(applicationContext)
                .filter {
                    (it["title"] as? String)?.lowercase()?.contains(q) == true ||
                        (it["artist"] as? String)?.lowercase()?.contains(q) == true ||
                        (it["album"] as? String)?.lowercase()?.contains(q) == true
                }
                .drop(page * pageSize.coerceIn(1, 100))
                .take(pageSize.coerceIn(1, 100))
                .mapNotNull(::mapToMediaItem)
            return Futures.immediateFuture(LibraryResult.ofItemList(ImmutableList.copyOf(items), params))
        }

        override fun onAddMediaItems(
            mediaSession: MediaSession,
            controller: MediaSession.ControllerInfo,
            mediaItems: List<MediaItem>
        ): ListenableFuture<List<MediaItem>> {
            val allById = MediaStoreScanner.scanLocalAudio(applicationContext)
                .associateBy { (it["id"] as? Number)?.toString() ?: "" }
            val resolved = mediaItems.mapNotNull { item ->
                val uri = item.localConfiguration?.uri
                if (uri != null && isAllowedMediaUri(uri)) {
                    item
                } else {
                    allById[item.mediaId]?.let(::mapToMediaItem)
                }
            }
            return Futures.immediateFuture(resolved)
        }
    }

    private fun browsableNode(id: String, title: String): MediaItem {
        return MediaItem.Builder()
            .setMediaId(id)
            .setMediaMetadata(
                MediaMetadata.Builder()
                    .setTitle(title)
                    .setIsBrowsable(true)
                    .setIsPlayable(false)
                    .build()
            )
            .build()
    }
}

