package com.vybe.music.vybe_music

import android.content.Intent
import com.vybe.music.vybe_music.bridge.BackupHelper
import com.vybe.music.vybe_music.bridge.LyricsHelper
import com.vybe.music.vybe_music.bridge.PermissionHelper
import com.vybe.music.vybe_music.bridge.PlaybackBridgeHandler
import com.vybe.music.vybe_music.bridge.VisualizerStreamHandler
import com.vybe.music.vybe_music.bridge.VybeMethodHandler
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private lateinit var permissionHelper: PermissionHelper
    private lateinit var lyricsHelper: LyricsHelper
    private lateinit var backupHelper: BackupHelper
    private var methodHandler: VybeMethodHandler? = null
    private var playbackHandler: PlaybackBridgeHandler? = null
    private var visualizerHandler: VisualizerStreamHandler? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        permissionHelper = PermissionHelper(this)
        lyricsHelper = LyricsHelper(this)
        backupHelper = BackupHelper(this)
        val coreHandler = VybeMethodHandler(this, permissionHelper, lyricsHelper, backupHelper)
        val pbHandler = PlaybackBridgeHandler(applicationContext)
        val visHandler = VisualizerStreamHandler(applicationContext)
        methodHandler = coreHandler
        playbackHandler = pbHandler
        visualizerHandler = visHandler

        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "com.vybe.music/core")
            .setMethodCallHandler(coreHandler)

        EventChannel(messenger, "com.vybe.music/media_changes")
            .setStreamHandler(coreHandler)

        MethodChannel(messenger, "com.vybe.music/playback")
            .setMethodCallHandler(pbHandler)

        EventChannel(messenger, "com.vybe.music/playback_state")
            .setStreamHandler(pbHandler)

        MethodChannel(messenger, "com.vybe.music/visualizer_ctrl")
            .setMethodCallHandler(visHandler)

        EventChannel(messenger, "com.vybe.music/visualizer")
            .setStreamHandler(visHandler)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        if (::permissionHelper.isInitialized &&
            permissionHelper.onRequestPermissionsResult(requestCode, grantResults)
        ) {
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (::lyricsHelper.isInitialized &&
            lyricsHelper.onActivityResult(requestCode, resultCode, data)
        ) {
            return
        }
        if (::backupHelper.isInitialized &&
            backupHelper.onActivityResult(requestCode, resultCode, data)
        ) {
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        methodHandler?.dispose()
        methodHandler = null
        playbackHandler?.dispose()
        playbackHandler = null
        visualizerHandler?.dispose()
        visualizerHandler = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
