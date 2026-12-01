package com.vybe.music.vybe_music.bridge

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import com.google.common.util.concurrent.ListenableFuture
import com.google.common.util.concurrent.MoreExecutors
import com.vybe.music.vybe_music.audio.MusicService
import com.vybe.music.vybe_music.audio.VybePlaybackRuntime
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Connects Flutter UI playback commands & state streams to the background
 * Media3 MusicService via MediaController + SessionToken.
 */
class PlaybackBridgeHandler(
    private val context: Context
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val mainHandler = Handler(Looper.getMainLooper())
    private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private var controllerFuture: ListenableFuture<MediaController>? = null
    private var stateSink: EventChannel.EventSink? = null

    private fun ensureService(onReady: (MusicService) -> Unit) {
        VybePlaybackRuntime.activeService?.let { service ->
            onReady(service)
            return
        }

        // Start MusicService via MediaController SessionToken so it binds cleanly.
        val token = SessionToken(context, ComponentName(context, MusicService::class.java))
        val future = controllerFuture ?: MediaController.Builder(context, token).buildAsync().also {
            controllerFuture = it
        }

        future.addListener(
            {
                VybePlaybackRuntime.activeService?.let(onReady) ?: run {
                    // Fallback explicit service start if binder hasn't populated activeService yet
                    context.startService(Intent(context, MusicService::class.java))
                    mainHandler.postDelayed({
                        VybePlaybackRuntime.activeService?.let(onReady)
                    }, 120L)
                }
            },
            MoreExecutors.directExecutor()
        )
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "playQueue" -> {
                @Suppress("UNCHECKED_CAST")
                val tracks = call.argument<List<Map<String, Any?>>>("tracks") ?: emptyList()
                val startIndex = call.argument<Int>("startIndex") ?: 0
                val positionMs = (call.argument<Number>("positionMs"))?.toLong() ?: 0L
                val autoPlay = call.argument<Boolean>("autoPlay") ?: true
                if (autoPlay) {
                    try {
                        context.startService(Intent(context, MusicService::class.java))
                    } catch (_: Exception) {
                    }
                }
                ensureService { service ->
                    service.setQueueAndPlay(tracks, startIndex, positionMs, autoPlay)
                    result.success(null)
                }
            }
            "play" -> {
                try {
                    context.startService(Intent(context, MusicService::class.java))
                } catch (_: Exception) {
                }
                ensureService {
                    it.play()
                    result.success(null)
                }
            }
            "pause" -> {
                VybePlaybackRuntime.activeService?.pause()
                result.success(null)
            }
            "seekTo" -> {
                val ms = (call.argument<Number>("positionMs"))?.toLong() ?: 0L
                VybePlaybackRuntime.activeService?.seekTo(ms)
                result.success(null)
            }
            "skipNext" -> {
                VybePlaybackRuntime.activeService?.skipNext()
                result.success(null)
            }
            "skipPrevious" -> {
                VybePlaybackRuntime.activeService?.skipPrevious()
                result.success(null)
            }
            "skipToIndex" -> {
                val index = call.argument<Int>("index") ?: 0
                VybePlaybackRuntime.activeService?.skipToIndex(index)
                result.success(null)
            }
            "setShuffle" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                ensureService {
                    it.setShuffle(enabled)
                    result.success(null)
                }
            }
            "setRepeatMode" -> {
                val mode = call.argument<String>("mode") ?: "off"
                ensureService {
                    it.setRepeatModeString(mode)
                    result.success(null)
                }
            }
            "setPlaybackSpeed" -> {
                val speed = (call.argument<Number>("speed"))?.toFloat() ?: 1.0f
                ensureService {
                    it.setPlaybackSpeed(speed)
                    result.success(null)
                }
            }
            "addTrackNext" -> {
                @Suppress("UNCHECKED_CAST")
                val track = call.argument<Map<String, Any?>>("track")
                if (track != null) {
                    ensureService {
                        it.addTrackNext(track)
                        result.success(null)
                    }
                } else {
                    result.success(null)
                }
            }
            "addTrackToEnd" -> {
                @Suppress("UNCHECKED_CAST")
                val track = call.argument<Map<String, Any?>>("track")
                if (track != null) {
                    ensureService {
                        it.addTrackToEnd(track)
                        result.success(null)
                    }
                } else {
                    result.success(null)
                }
            }
            "removeFromQueue" -> {
                val index = call.argument<Int>("index") ?: -1
                VybePlaybackRuntime.activeService?.removeFromQueue(index)
                result.success(null)
            }
            "moveQueueItem" -> {
                val oldIdx = call.argument<Int>("oldIndex") ?: 0
                val newIdx = call.argument<Int>("newIndex") ?: 0
                VybePlaybackRuntime.activeService?.moveQueueItem(oldIdx, newIdx)
                result.success(null)
            }
            "setCrossfadeSeconds" -> {
                val seconds = call.argument<Int>("seconds") ?: 0
                ensureService {
                    it.setCrossfadeSeconds(seconds)
                    result.success(null)
                }
            }
            "setSleepTimer" -> {
                val minutes = call.argument<Int>("minutes") ?: 0
                val endOfTrack = call.argument<Boolean>("endOfTrack") ?: false
                ensureService {
                    it.setSleepTimer(minutes, endOfTrack)
                    result.success(null)
                }
            }
            "cancelSleepTimer" -> {
                VybePlaybackRuntime.activeService?.cancelSleepTimer()
                result.success(null)
            }
            "setEqEnabled" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                VybePlaybackRuntime.effectController.setEqEnabled(enabled)
                VybePlaybackRuntime.activeService?.let {
                    VybePlaybackRuntime.notifyState(it.currentStateMap())
                }
                result.success(null)
            }
            "setEqBandLevel" -> {
                val band = call.argument<Int>("band") ?: 0
                val levelMb = call.argument<Int>("levelMb") ?: 0
                VybePlaybackRuntime.effectController.setBandLevel(band, levelMb)
                VybePlaybackRuntime.activeService?.let {
                    VybePlaybackRuntime.notifyState(it.currentStateMap())
                }
                result.success(null)
            }
            "applyEqPreset" -> {
                val preset = call.argument<String>("preset") ?: "Flat"
                VybePlaybackRuntime.effectController.applyPreset(preset)
                VybePlaybackRuntime.activeService?.let {
                    VybePlaybackRuntime.notifyState(it.currentStateMap())
                }
                result.success(null)
            }
            "setBassBoost" -> {
                val strength = call.argument<Int>("strength") ?: 0
                VybePlaybackRuntime.effectController.setBassBoostStrength(strength)
                VybePlaybackRuntime.activeService?.let {
                    VybePlaybackRuntime.notifyState(it.currentStateMap())
                }
                result.success(null)
            }
            "setNormalization" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                VybePlaybackRuntime.effectController.setNormalizationEnabled(enabled)
                VybePlaybackRuntime.activeService?.let {
                    VybePlaybackRuntime.notifyState(it.currentStateMap())
                }
                result.success(null)
            }
            "getVolume" -> {
                val max = audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
                val current = audioManager.getStreamVolume(AudioManager.STREAM_MUSIC)
                result.success(current.toDouble() / max.toDouble())
            }
            "setVolume" -> {
                val normalized = (call.argument<Number>("volume"))?.toDouble()?.coerceIn(0.0, 1.0) ?: 0.5
                val max = audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
                val target = (normalized * max).toInt().coerceIn(0, max)
                audioManager.setStreamVolume(AudioManager.STREAM_MUSIC, target, 0)
                result.success(null)
            }
            "getPlaybackState" -> {
                result.success(VybePlaybackRuntime.activeService?.currentStateMap())
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        stateSink = events
        VybePlaybackRuntime.stateListener = { state ->
            mainHandler.post {
                stateSink?.success(state)
            }
        }
        VybePlaybackRuntime.activeService?.let {
            stateSink?.success(it.currentStateMap())
        }
    }

    override fun onCancel(arguments: Any?) {
        VybePlaybackRuntime.stateListener = null
        stateSink = null
    }

    fun dispose() {
        VybePlaybackRuntime.stateListener = null
        stateSink = null
        controllerFuture?.let { MediaController.releaseFuture(it) }
        controllerFuture = null
    }
}

