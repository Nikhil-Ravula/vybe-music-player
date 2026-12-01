package com.vybe.music.vybe_music.audio

import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

/**
 * Tracks 7-day on-device usage telemetry:
 * - Active playback duration (ms)
 * - Songs played count
 * - Visualizer active duration (ms)
 * - Observed system battery drain (% and mAh via BatteryManager) while VYBE is
 *   actively playing or running the visualizer on battery (never when charging).
 */
class UsageTracker(context: Context) {

    private val appContext = context.applicationContext
    private val prefs = appContext.getSharedPreferences("vybe_usage_7d", Context.MODE_PRIVATE)
    private val batteryManager = appContext.getSystemService(Context.BATTERY_SERVICE) as BatteryManager
    private val dateFormat = SimpleDateFormat("yyyy-MM-dd", Locale.US)
    private val dayLabelFormat = SimpleDateFormat("EEE", Locale.US)

    private var lastPlaybackSampleMs: Long = 0L
    private var lastVisualizerSampleMs: Long = 0L
    private var isPlayingNow: Boolean = false
    private var isVisualizerNow: Boolean = false

    private var lastBatteryPct: Int = -1
    private var lastChargeUah: Long = -1L

    @Synchronized
    fun onPlaybackStateChanged(isPlaying: Boolean) {
        val now = System.currentTimeMillis()
        flushPlaybackDelta(now)
        sampleBatteryDelta(isActiveSession = isPlaying || isVisualizerNow)
        isPlayingNow = isPlaying
        lastPlaybackSampleMs = if (isPlaying) now else 0L
    }

    @Synchronized
    fun onPlaybackTick() {
        val now = System.currentTimeMillis()
        if (isPlayingNow) {
            flushPlaybackDelta(now)
        }
        if (isVisualizerNow) {
            flushVisualizerDelta(now)
        }
        sampleBatteryDelta(isActiveSession = isPlayingNow || isVisualizerNow)
    }

    @Synchronized
    fun onVisualizerStateChanged(active: Boolean) {
        val now = System.currentTimeMillis()
        flushVisualizerDelta(now)
        sampleBatteryDelta(isActiveSession = isPlayingNow || active)
        isVisualizerNow = active
        lastVisualizerSampleMs = if (active) now else 0L
    }

    @Synchronized
    fun recordSongStarted() {
        val key = todayKey()
        val bucket = readBucket(key)
        bucket.put("songsPlayed", bucket.optInt("songsPlayed", 0) + 1)
        writeBucket(key, bucket)
        pruneOldBuckets()
    }

    @Synchronized
    fun getLast7DaysReport(): List<Map<String, Any>> {
        onPlaybackTick()
        val cal = Calendar.getInstance()
        cal.add(Calendar.DAY_OF_YEAR, -6)

        val result = mutableListOf<Map<String, Any>>()
        for (i in 0 until 7) {
            val dateKey = dateFormat.format(cal.time)
            val dayLabel = if (i == 6) "Today" else dayLabelFormat.format(cal.time)
            val bucket = readBucket(dateKey)
            result.add(
                mapOf(
                    "date" to dateKey,
                    "label" to dayLabel,
                    "listeningMs" to bucket.optLong("listeningMs", 0L),
                    "songsPlayed" to bucket.optInt("songsPlayed", 0),
                    "visualizerMs" to bucket.optLong("visualizerMs", 0L),
                    "batteryPct" to bucket.optDouble("batteryPct", 0.0),
                    "batteryMah" to bucket.optDouble("batteryMah", 0.0)
                )
            )
            cal.add(Calendar.DAY_OF_YEAR, 1)
        }
        return result
    }

    @Synchronized
    fun clearStats() {
        prefs.edit().clear().apply()
        lastBatteryPct = -1
        lastChargeUah = -1L
    }

    private fun flushPlaybackDelta(now: Long) {
        if (isPlayingNow && lastPlaybackSampleMs > 0L) {
            val delta = (now - lastPlaybackSampleMs).coerceIn(0L, 60_000L)
            if (delta > 0L) {
                val key = todayKey()
                val bucket = readBucket(key)
                bucket.put("listeningMs", bucket.optLong("listeningMs", 0L) + delta)
                writeBucket(key, bucket)
            }
        }
        lastPlaybackSampleMs = if (isPlayingNow) now else 0L
    }

    private fun flushVisualizerDelta(now: Long) {
        if (isVisualizerNow && lastVisualizerSampleMs > 0L) {
            val delta = (now - lastVisualizerSampleMs).coerceIn(0L, 60_000L)
            if (delta > 0L) {
                val key = todayKey()
                val bucket = readBucket(key)
                bucket.put("visualizerMs", bucket.optLong("visualizerMs", 0L) + delta)
                writeBucket(key, bucket)
            }
        }
        lastVisualizerSampleMs = if (isVisualizerNow) now else 0L
    }

    private fun sampleBatteryDelta(isActiveSession: Boolean) {
        val statusIntent = appContext.registerReceiver(
            null,
            IntentFilter(Intent.ACTION_BATTERY_CHANGED)
        )
        val status = statusIntent?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
        val isCharging = status == BatteryManager.BATTERY_STATUS_CHARGING ||
            status == BatteryManager.BATTERY_STATUS_FULL

        val currentPct = batteryManager.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
        val currentUah = batteryManager.getLongProperty(BatteryManager.BATTERY_PROPERTY_CHARGE_COUNTER)

        if (isCharging || !isActiveSession) {
            lastBatteryPct = currentPct
            lastChargeUah = currentUah
            return
        }

        var pctDelta = 0.0
        if (lastBatteryPct in 1..100 && currentPct in 0..100 && currentPct < lastBatteryPct) {
            val diff = lastBatteryPct - currentPct
            if (diff in 1..15) {
                pctDelta = diff.toDouble()
            }
        }

        var mahDelta = 0.0
        if (lastChargeUah > 0L && currentUah > 0L && currentUah < lastChargeUah) {
            val diffMah = (lastChargeUah - currentUah) / 1000.0
            if (diffMah in 0.1..1000.0) {
                mahDelta = diffMah
            }
        }

        if (pctDelta > 0.0 || mahDelta > 0.0) {
            val key = todayKey()
            val bucket = readBucket(key)
            if (pctDelta > 0.0) {
                bucket.put("batteryPct", bucket.optDouble("batteryPct", 0.0) + pctDelta)
            }
            if (mahDelta > 0.0) {
                bucket.put("batteryMah", bucket.optDouble("batteryMah", 0.0) + mahDelta)
            }
            writeBucket(key, bucket)
        }

        lastBatteryPct = currentPct
        lastChargeUah = currentUah
    }

    private fun todayKey(): String = dateFormat.format(Calendar.getInstance().time)

    private fun readBucket(dateKey: String): JSONObject {
        val raw = prefs.getString("day_$dateKey", null) ?: return JSONObject()
        return try {
            JSONObject(raw)
        } catch (_: Exception) {
            JSONObject()
        }
    }

    private fun writeBucket(dateKey: String, obj: JSONObject) {
        prefs.edit().putString("day_$dateKey", obj.toString()).apply()
    }

    private fun pruneOldBuckets() {
        val cal = Calendar.getInstance()
        cal.add(Calendar.DAY_OF_YEAR, -14)
        val cutoff = dateFormat.format(cal.time)
        val editor = prefs.edit()
        var changed = false
        for (key in prefs.all.keys) {
            if (key.startsWith("day_")) {
                val datePart = key.removePrefix("day_")
                if (datePart < cutoff) {
                    editor.remove(key)
                    changed = true
                }
            }
        }
        if (changed) editor.apply()
    }
}

