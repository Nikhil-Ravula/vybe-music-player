package com.vybe.music.vybe_music.bridge

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import com.vybe.music.vybe_music.audio.FftAnalyzer
import com.vybe.music.vybe_music.audio.VybePlaybackRuntime
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit

/**
 * Streams real-time FFT, frequency band, beat, and waveform frames to Flutter ONLY
 * when the visualizer surface is active, the screen is interactive, and playback runs.
 * Immediately stops all PCM copying and FFT computation on background or screen-off.
 */
class VisualizerStreamHandler(
    private val context: Context
) : EventChannel.StreamHandler, MethodChannel.MethodCallHandler {

    private val analyzer = FftAnalyzer()
    private val scheduler = Executors.newSingleThreadScheduledExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val powerManager = context.getSystemService(Context.POWER_SERVICE) as PowerManager

    private var eventSink: EventChannel.EventSink? = null
    private var scheduledTask: ScheduledFuture<*>? = null

    @Volatile
    private var uiVisible: Boolean = false

    @Volatile
    private var screenInteractive: Boolean = powerManager.isInteractive

    @Volatile
    private var targetFps: Int = 60

    private var screenReceiverRegistered = false

    private val screenStateReceiver = object : BroadcastReceiver() {
        override fun onReceive(ctx: Context?, intent: Intent?) {
            when (intent?.action) {
                Intent.ACTION_SCREEN_OFF -> {
                    screenInteractive = false
                    updatePipelineState()
                }
                Intent.ACTION_SCREEN_ON, Intent.ACTION_USER_PRESENT -> {
                    screenInteractive = powerManager.isInteractive
                    updatePipelineState()
                }
            }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "setConfig" -> {
                val visible = call.argument<Boolean>("visible") ?: uiVisible
                val fps = (call.argument<Int>("fpsCap") ?: 60).coerceIn(15, 60)
                val sensitivity = (call.argument<Number>("sensitivity"))?.toFloat() ?: 1.0f

                val fpsChanged = fps != targetFps
                uiVisible = visible
                targetFps = fps
                analyzer.sensitivity = sensitivity

                if (fpsChanged && scheduledTask != null) {
                    stopLoop()
                }
                updatePipelineState()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        registerScreenReceiver()
        screenInteractive = powerManager.isInteractive
        updatePipelineState()
    }

    override fun onCancel(arguments: Any?) {
        uiVisible = false
        eventSink = null
        unregisterScreenReceiver()
        updatePipelineState()
    }

    @Synchronized
    private fun updatePipelineState() {
        val shouldRun = eventSink != null && uiVisible && screenInteractive
        VybePlaybackRuntime.usageTracker(context).onVisualizerStateChanged(shouldRun)
        if (shouldRun) {
            if (VybePlaybackRuntime.audioBufferSink.pcmListener == null) {
                VybePlaybackRuntime.audioBufferSink.pcmListener = { buffer, sr, ch, enc ->
                    analyzer.pushPcmBuffer(buffer, sr, ch, enc)
                }
            }
            if (scheduledTask == null) {
                val intervalMs = (1000L / targetFps).coerceAtLeast(16L)
                scheduledTask = scheduler.scheduleAtFixedRate(
                    {
                        if (eventSink == null || !screenInteractive || !uiVisible) {
                            return@scheduleAtFixedRate
                        }
                        val frame = if (VybePlaybackRuntime.isAudioPlaying) {
                            analyzer.computeFrame()
                        } else {
                            analyzer.decayToIdle()
                        }
                        mainHandler.post {
                            eventSink?.success(frame)
                        }
                    },
                    0L,
                    intervalMs,
                    TimeUnit.MILLISECONDS
                )
            }
        } else {
            VybePlaybackRuntime.audioBufferSink.pcmListener = null
            stopLoop()
            analyzer.reset()
        }
    }

    private fun stopLoop() {
        scheduledTask?.cancel(false)
        scheduledTask = null
    }

    private fun registerScreenReceiver() {
        if (screenReceiverRegistered) return
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_USER_PRESENT)
        }
        context.registerReceiver(screenStateReceiver, filter)
        screenReceiverRegistered = true
    }

    private fun unregisterScreenReceiver() {
        if (!screenReceiverRegistered) return
        try {
            context.unregisterReceiver(screenStateReceiver)
        } catch (_: Exception) {
        }
        screenReceiverRegistered = false
    }

    fun dispose() {
        uiVisible = false
        eventSink = null
        unregisterScreenReceiver()
        VybePlaybackRuntime.audioBufferSink.pcmListener = null
        stopLoop()
        scheduler.shutdownNow()
    }
}
