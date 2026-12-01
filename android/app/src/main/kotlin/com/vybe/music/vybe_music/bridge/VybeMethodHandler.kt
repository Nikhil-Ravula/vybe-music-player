package com.vybe.music.vybe_music.bridge

import android.app.Activity
import android.os.Handler
import android.os.Looper
import com.vybe.music.vybe_music.audio.MediaStoreChangeObserver
import com.vybe.music.vybe_music.audio.MediaStoreScanner
import com.vybe.music.vybe_music.audio.VybePlaybackRuntime
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Bridges Flutter core platform calls (permissions, MediaStore scan, artwork, URI checks).
 */
class VybeMethodHandler(
    private val activity: Activity,
    private val permissionHelper: PermissionHelper,
    private val lyricsHelper: LyricsHelper,
    private val backupHelper: BackupHelper
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val ioExecutor = Executors.newFixedThreadPool(3)
    private val mainHandler = Handler(Looper.getMainLooper())
    private var mediaChangeSink: EventChannel.EventSink? = null
    private var observer: MediaStoreChangeObserver? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasAudioPermission" -> result.success(permissionHelper.hasAudioPermission())
            "requestAudioPermission" -> permissionHelper.requestAudioPermission(result)
            "hasNotificationPermission" -> result.success(permissionHelper.hasNotificationPermission())
            "requestNotificationPermission" -> permissionHelper.requestNotificationPermission(result)
            "openAppSettings" -> {
                permissionHelper.openAppSettings()
                result.success(null)
            }
            "scanLocalMusic" -> {
                if (!permissionHelper.hasAudioPermission()) {
                    result.error("PERMISSION_DENIED", "Audio read permission is not granted.", null)
                    return
                }
                val appContext = activity.applicationContext
                ioExecutor.execute {
                    val tracks = MediaStoreScanner.scanLocalAudio(appContext)
                    mainHandler.post { result.success(tracks) }
                }
            }
            "getAlbumArt" -> {
                val songId = (call.argument<Number>("songId"))?.toLong()
                val albumId = (call.argument<Number>("albumId"))?.toLong()
                if (songId == null) {
                    result.error("INVALID_ARGS", "songId is required", null)
                    return
                }
                val appContext = activity.applicationContext
                ioExecutor.execute {
                    val bytes = MediaStoreScanner.loadAlbumArt(appContext, songId, albumId)
                    mainHandler.post { result.success(bytes) }
                }
            }
            "checkUriReadable" -> {
                val uri = call.argument<String>("contentUri")
                if (uri.isNullOrBlank()) {
                    result.success(false)
                    return
                }
                val appContext = activity.applicationContext
                ioExecutor.execute {
                    val ok = MediaStoreScanner.checkUriReadable(appContext, uri)
                    mainHandler.post { result.success(ok) }
                }
            }
            "findSidecarLrc" -> {
                val uri = call.argument<String>("contentUri")
                if (uri.isNullOrBlank()) {
                    result.success(null)
                    return
                }
                ioExecutor.execute {
                    val text = lyricsHelper.findSidecarLrc(uri)
                    mainHandler.post { result.success(text) }
                }
            }
            "pickLrcFile" -> lyricsHelper.openLrcPicker(result)
            "exportBackupJson" -> {
                val json = call.argument<String>("json")
                if (json == null) {
                    result.error("INVALID_ARGS", "json payload is required", null)
                    return
                }
                backupHelper.exportBackup(json, result)
            }
            "importBackupJson" -> backupHelper.importBackup(result)
            "getSevenDayUsage" -> {
                val report = VybePlaybackRuntime.usageTracker(activity.applicationContext)
                    .getLast7DaysReport()
                result.success(report)
            }
            "clearSevenDayUsage" -> {
                VybePlaybackRuntime.usageTracker(activity.applicationContext).clearStats()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        mediaChangeSink = events
        if (observer == null) {
            observer = MediaStoreChangeObserver(activity.applicationContext) {
                mainHandler.post {
                    mediaChangeSink?.success("media_changed")
                }
            }
        }
        observer?.register()
    }

    override fun onCancel(arguments: Any?) {
        observer?.unregister()
        mediaChangeSink = null
    }

    fun dispose() {
        observer?.unregister()
        observer = null
        ioExecutor.shutdownNow()
    }
}

