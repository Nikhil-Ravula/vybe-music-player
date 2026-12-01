package com.vybe.music.vybe_music.audio

import android.media.audiofx.BassBoost
import android.media.audiofx.Equalizer
import android.media.audiofx.LoudnessEnhancer
import kotlin.math.roundToInt

/**
 * Controls real Android DSP audio effects (Equalizer, BassBoost, LoudnessEnhancer)
 * bound directly to ExoPlayer's audioSessionId. Never simulates fake sliders.
 */
class AudioEffectController {

    private var sessionId: Int = 0
    private var equalizer: Equalizer? = null
    private var bassBoost: BassBoost? = null
    private var loudnessEnhancer: LoudnessEnhancer? = null

    private var eqEnabled: Boolean = false
    private var bassStrength: Int = 0 // 0..1000
    private var normalizationEnabled: Boolean = false
    private var activePreset: String = "Flat"
    private val customBandLevels = mutableListOf<Int>()

    companion object {
        val curatedPresets = listOf(
            "Flat",
            "Deep Bass",
            "Electronic",
            "Vocal Clarity",
            "Treble Spark",
            "Midnight Lounge"
        )
    }

    @Synchronized
    fun bindToSession(audioSessionId: Int) {
        if (audioSessionId <= 0 || audioSessionId == this.sessionId && equalizer != null) {
            return
        }
        release()
        this.sessionId = audioSessionId

        try {
            val eq = Equalizer(0, audioSessionId)
            eq.enabled = eqEnabled
            val numBands = eq.numberOfBands.toInt()
            if (customBandLevels.size != numBands) {
                customBandLevels.clear()
                for (i in 0 until numBands) {
                    customBandLevels.add(eq.getBandLevel(i.toShort()).toInt())
                }
            } else {
                for (i in 0 until numBands) {
                    eq.setBandLevel(i.toShort(), customBandLevels[i].toShort())
                }
            }
            equalizer = eq
        } catch (_: Exception) {
            equalizer = null
        }

        try {
            val bb = BassBoost(0, audioSessionId)
            bb.enabled = bassStrength > 0
            if (bb.strengthSupported) {
                bb.setStrength(bassStrength.coerceIn(0, 1000).toShort())
            }
            bassBoost = bb
        } catch (_: Exception) {
            bassBoost = null
        }

        try {
            val le = LoudnessEnhancer(audioSessionId)
            le.setTargetGain(if (normalizationEnabled) 350 else 0)
            le.enabled = normalizationEnabled
            loudnessEnhancer = le
        } catch (_: Exception) {
            loudnessEnhancer = null
        }
    }

    @Synchronized
    fun setEqEnabled(enabled: Boolean) {
        eqEnabled = enabled
        try {
            equalizer?.enabled = enabled
        } catch (_: Exception) {
        }
    }

    @Synchronized
    fun setBandLevel(bandIndex: Int, levelMb: Int) {
        val eq = equalizer ?: return
        try {
            val range = eq.bandLevelRange
            val clamped = levelMb.coerceIn(range[0].toInt(), range[1].toInt())
            eq.setBandLevel(bandIndex.toShort(), clamped.toShort())
            if (bandIndex in customBandLevels.indices) {
                customBandLevels[bandIndex] = clamped
            }
            activePreset = "Custom"
        } catch (_: Exception) {
        }
    }

    @Synchronized
    fun applyPreset(presetName: String) {
        val eq = equalizer ?: return
        try {
            val range = eq.bandLevelRange
            val minMb = range[0].toInt()
            val maxMb = range[1].toInt()
            val count = eq.numberOfBands.toInt()
            if (count <= 0) return

            val curve: List<Double> = when (presetName) {
                "Deep Bass" -> listOf(0.75, 0.50, 0.05, -0.10, 0.10)
                "Electronic" -> listOf(0.60, 0.35, -0.15, 0.30, 0.60)
                "Vocal Clarity" -> listOf(-0.25, 0.05, 0.55, 0.45, 0.15)
                "Treble Spark" -> listOf(-0.10, 0.0, 0.20, 0.50, 0.75)
                "Midnight Lounge" -> listOf(0.40, 0.25, 0.10, -0.15, -0.25)
                else -> listOf(0.0, 0.0, 0.0, 0.0, 0.0) // Flat
            }

            customBandLevels.clear()
            for (i in 0 until count) {
                val normPos = if (count == 1) 0.5 else i.toDouble() / (count - 1)
                val curveIdx = (normPos * (curve.size - 1)).roundToInt().coerceIn(0, curve.size - 1)
                val factor = curve[curveIdx]
                val targetMb = if (factor >= 0) {
                    (factor * maxMb).roundToInt()
                } else {
                    (-factor * minMb).roundToInt()
                }
                val clamped = targetMb.coerceIn(minMb, maxMb)
                eq.setBandLevel(i.toShort(), clamped.toShort())
                customBandLevels.add(clamped)
            }
            activePreset = presetName
            if (!eqEnabled && presetName != "Flat") {
                eqEnabled = true
                eq.enabled = true
            }
        } catch (_: Exception) {
        }
    }

    @Synchronized
    fun setBassBoostStrength(strength: Int) {
        bassStrength = strength.coerceIn(0, 1000)
        try {
            bassBoost?.let { bb ->
                bb.enabled = bassStrength > 0
                if (bb.strengthSupported) {
                    bb.setStrength(bassStrength.toShort())
                }
            }
        } catch (_: Exception) {
        }
    }

    @Synchronized
    fun setNormalizationEnabled(enabled: Boolean) {
        normalizationEnabled = enabled
        try {
            loudnessEnhancer?.let { le ->
                le.setTargetGain(if (enabled) 350 else 0)
                le.enabled = enabled
            }
        } catch (_: Exception) {
        }
    }

    @Synchronized
    fun toMap(): Map<String, Any?> {
        val eq = equalizer
        val bands = mutableListOf<Map<String, Any>>()
        var minMb = -1500
        var maxMb = 1500
        if (eq != null) {
            try {
                val range = eq.bandLevelRange
                minMb = range[0].toInt()
                maxMb = range[1].toInt()
                val count = eq.numberOfBands.toInt()
                for (i in 0 until count) {
                    bands.add(
                        mapOf(
                            "index" to i,
                            "centerHz" to (eq.getCenterFreq(i.toShort()) / 1000),
                            "levelMb" to eq.getBandLevel(i.toShort()).toInt()
                        )
                    )
                }
            } catch (_: Exception) {
            }
        }
        return mapOf(
            "eqSupported" to (eq != null),
            "eqEnabled" to eqEnabled,
            "minMb" to minMb,
            "maxMb" to maxMb,
            "bands" to bands,
            "activePreset" to activePreset,
            "presets" to curatedPresets,
            "bassBoostSupported" to (bassBoost != null),
            "bassBoostStrength" to bassStrength,
            "normalizationSupported" to (loudnessEnhancer != null),
            "normalizationEnabled" to normalizationEnabled
        )
    }

    @Synchronized
    fun release() {
        try {
            equalizer?.release()
        } catch (_: Exception) {
        }
        try {
            bassBoost?.release()
        } catch (_: Exception) {
        }
        try {
            loudnessEnhancer?.release()
        } catch (_: Exception) {
        }
        equalizer = null
        bassBoost = null
        loudnessEnhancer = null
        sessionId = 0
    }
}

