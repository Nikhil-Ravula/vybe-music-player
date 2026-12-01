package com.vybe.music.vybe_music.audio

import androidx.media3.common.C
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * High-performance, zero-allocation-per-frame PCM -> FFT -> Frequency Band & Beat analyzer.
 * Uses pre-allocated buffers, a Hann window, radix-2 Cooley-Tukey FFT, logarithmic
 * spectrum binning, adaptive AGC normalization, and spectral-flux beat detection.
 */
class FftAnalyzer {

    companion object {
        const val FFT_SIZE = 2048
        const val HALF_FFT = FFT_SIZE / 2
        const val SPECTRUM_BINS = 64
        const val WAVEFORM_SAMPLES = 64
        const val OUTPUT_LENGTH = 6 + SPECTRUM_BINS + WAVEFORM_SAMPLES // 134 doubles
        private const val RING_SIZE = 4096
        private const val HISTORY_FRAMES = 43
    }

    private val ringBuffer = FloatArray(RING_SIZE)
    private var ringWritePos = 0
    private val ringLock = Any()

    // Precomputed Hann window and bit-reversal / twiddle tables
    private val hannWindow = FloatArray(FFT_SIZE) { i ->
        (0.5 * (1.0 - cos(2.0 * PI * i / (FFT_SIZE - 1)))).toFloat()
    }
    private val bitRev = IntArray(FFT_SIZE)
    private val cosTable = FloatArray(HALF_FFT)
    private val sinTable = FloatArray(HALF_FFT)

    // Pre-allocated working arrays for zero GC churn
    private val real = FloatArray(FFT_SIZE)
    private val imag = FloatArray(FFT_SIZE)
    private val magnitudes = FloatArray(HALF_FFT)
    private val prevMagnitudes = FloatArray(HALF_FFT)
    private val smoothedBins = FloatArray(SPECTRUM_BINS)
    private val outputFrame = DoubleArray(OUTPUT_LENGTH)

    // Beat detector rolling low-band flux history
    private val fluxHistory = FloatArray(HISTORY_FRAMES)
    private var fluxHistoryIdx = 0
    private var fluxHistoryCount = 0
    private var lastBeatTimeMs = 0L
    private var beatImpulse = 0f
    private var beatSequence = 0L
    private var prevBassEnergy = 0f

    // Smoothed band envelopes & adaptive AGC peak
    private var smoothBass = 0f
    private var smoothMid = 0f
    private var smoothTreble = 0f
    private var smoothEnergy = 0f
    private var agcPeak = 0.35f

    @Volatile
    var sampleRateHz: Int = 44100
        private set

    @Volatile
    var sensitivity: Float = 1.0f

    init {
        val bits = Integer.numberOfTrailingZeros(FFT_SIZE)
        for (i in 0 until FFT_SIZE) {
            var rev = 0
            var x = i
            for (b in 0 until bits) {
                rev = (rev shl 1) or (x and 1)
                x = x ushr 1
            }
            bitRev[i] = rev
        }
        for (i in 0 until HALF_FFT) {
            val angle = -2.0 * PI * i / FFT_SIZE
            cosTable[i] = cos(angle).toFloat()
            sinTable[i] = sin(angle).toFloat()
        }
    }

    fun reset() {
        synchronized(ringLock) {
            ringBuffer.fill(0f)
            ringWritePos = 0
        }
        prevMagnitudes.fill(0f)
        smoothedBins.fill(0f)
        fluxHistory.fill(0f)
        fluxHistoryIdx = 0
        fluxHistoryCount = 0
        beatImpulse = 0f
        prevBassEnergy = 0f
        smoothBass = 0f
        smoothMid = 0f
        smoothTreble = 0f
        smoothEnergy = 0f
        agcPeak = 0.35f
        outputFrame.fill(0.0)
    }

    /**
     * Smoothly decays envelopes toward zero when playback is paused so
     * visualizers settle naturally without displaying frozen bars.
     */
    fun decayToIdle(): DoubleArray {
        smoothBass *= 0.82f
        smoothMid *= 0.82f
        smoothTreble *= 0.82f
        smoothEnergy *= 0.82f
        beatImpulse *= 0.78f
        if (smoothBass < 0.005f) smoothBass = 0f
        if (smoothMid < 0.005f) smoothMid = 0f
        if (smoothTreble < 0.005f) smoothTreble = 0f
        if (smoothEnergy < 0.005f) smoothEnergy = 0f
        if (beatImpulse < 0.005f) beatImpulse = 0f

        for (i in 0 until SPECTRUM_BINS) {
            smoothedBins[i] *= 0.82f
            if (smoothedBins[i] < 0.005f) smoothedBins[i] = 0f
            outputFrame[6 + i] = smoothedBins[i].toDouble()
        }
        for (w in 0 until WAVEFORM_SAMPLES) {
            outputFrame[6 + SPECTRUM_BINS + w] *= 0.75
        }
        outputFrame[0] = smoothBass.toDouble()
        outputFrame[1] = smoothMid.toDouble()
        outputFrame[2] = smoothTreble.toDouble()
        outputFrame[3] = smoothEnergy.toDouble()
        outputFrame[4] = beatImpulse.toDouble()
        outputFrame[5] = beatSequence.toDouble()
        return outputFrame.copyOf()
    }

    /**
     * Appends decoded PCM audio samples from ExoPlayer's AudioSink into the ring buffer.
     * Uses duplicate() without mutating ExoPlayer's ByteBuffer position/limit.
     */
    fun pushPcmBuffer(
        buffer: ByteBuffer,
        sampleRate: Int,
        channelCount: Int,
        encoding: Int
    ) {
        if (sampleRate > 0) {
            this.sampleRateHz = sampleRate
        }
        val channels = max(1, channelCount)
        val dup = buffer.duplicate().order(ByteOrder.LITTLE_ENDIAN)

        synchronized(ringLock) {
            when (encoding) {
                C.ENCODING_PCM_16BIT -> {
                    val totalShorts = dup.remaining() / 2
                    val frames = totalShorts / channels
                    val step = if (frames > FFT_SIZE) frames / FFT_SIZE else 1
                    var f = 0
                    while (f < frames) {
                        var sum = 0f
                        for (c in 0 until channels) {
                            sum += dup.getShort(((f * channels + c) * 2)).toFloat() / 32768f
                        }
                        ringBuffer[ringWritePos] = sum / channels
                        ringWritePos = (ringWritePos + 1) and (RING_SIZE - 1)
                        if (step > 1) {
                            f += step
                        } else {
                            f++
                        }
                    }
                }
                C.ENCODING_PCM_FLOAT -> {
                    val totalFloats = dup.remaining() / 4
                    val frames = totalFloats / channels
                    val step = if (frames > FFT_SIZE) frames / FFT_SIZE else 1
                    var f = 0
                    while (f < frames) {
                        var sum = 0f
                        for (c in 0 until channels) {
                            sum += dup.getFloat(((f * channels + c) * 4))
                        }
                        ringBuffer[ringWritePos] = (sum / channels).coerceIn(-1f, 1f)
                        ringWritePos = (ringWritePos + 1) and (RING_SIZE - 1)
                        if (step > 1) {
                            f += step
                        } else {
                            f++
                        }
                    }
                }
                else -> return
            }
        }
    }

    /**
     * Computes one FFT analysis frame and returns a DoubleArray copy for EventChannel transport.
     */
    fun computeFrame(): DoubleArray {
        val sr = sampleRateHz.coerceIn(8000, 192000)

        // 1. Snapshot latest FFT_SIZE samples from circular ring buffer + time-domain RMS
        var timeSumSq = 0f
        synchronized(ringLock) {
            val start = (ringWritePos - FFT_SIZE + RING_SIZE) and (RING_SIZE - 1)
            for (i in 0 until FFT_SIZE) {
                val sample = ringBuffer[(start + i) and (RING_SIZE - 1)]
                timeSumSq += sample * sample
                val revIdx = bitRev[i]
                real[revIdx] = sample * hannWindow[i]
                imag[revIdx] = 0f
            }
            // Downsampled normalized waveform (64 points)
            val stride = FFT_SIZE / WAVEFORM_SAMPLES
            val waveStart = (ringWritePos - FFT_SIZE + RING_SIZE) and (RING_SIZE - 1)
            for (w in 0 until WAVEFORM_SAMPLES) {
                val s = ringBuffer[(waveStart + w * stride) and (RING_SIZE - 1)]
                outputFrame[6 + SPECTRUM_BINS + w] = s.toDouble().coerceIn(-1.0, 1.0)
            }
        }

        val rmsEnergy = sqrt(timeSumSq / FFT_SIZE).coerceIn(0f, 1f)

        // 2. In-place iterative Cooley-Tukey FFT
        var size = 2
        while (size <= FFT_SIZE) {
            val halfSize = size ushr 1
            val tableStep = FFT_SIZE / size
            var i = 0
            while (i < FFT_SIZE) {
                var k = 0
                for (j in i until i + halfSize) {
                    val wr = cosTable[k]
                    val wi = sinTable[k]
                    val m = j + halfSize
                    val tr = wr * real[m] - wi * imag[m]
                    val ti = wr * imag[m] + wi * real[m]
                    real[m] = real[j] - tr
                    imag[m] = imag[j] - ti
                    real[j] += tr
                    imag[j] += ti
                    k += tableStep
                }
                i += size
            }
            size = size shl 1
        }

        // 3. Magnitudes & low-band spectral flux for beat detection
        val normFactor = 2.0f / FFT_SIZE
        val binHz = sr.toFloat() / FFT_SIZE
        val bassMaxBin = freqToBin(250f, binHz)
        val midMaxBin = freqToBin(4000f, binHz)
        val trebleMaxBin = freqToBin(min(20000f, sr * 0.48f), binHz)
        val bassMinBin = freqToBin(20f, binHz).coerceAtLeast(1)

        var fluxSum = 0f
        for (b in 1 until HALF_FFT) {
            val mag = sqrt(real[b] * real[b] + imag[b] * imag[b]) * normFactor
            // Perceptual log compression
            val logMag = ln(1f + mag * 38f)
            magnitudes[b] = logMag
            if (b in bassMinBin..bassMaxBin) {
                val diff = logMag - prevMagnitudes[b]
                if (diff > 0f) fluxSum += diff
            }
            prevMagnitudes[b] = logMag
        }

        // 4. Band averages
        val rawBass = averageRange(bassMinBin, bassMaxBin)
        val rawMid = averageRange(bassMaxBin + 1, midMaxBin)
        val rawTreble = averageRange(midMaxBin + 1, trebleMaxBin)

        val frameMax = max(max(rawBass, rawMid), max(rawTreble, 0.05f))
        agcPeak = max(frameMax, agcPeak * 0.994f).coerceAtLeast(0.22f)

        val normBass = (rawBass / agcPeak).coerceIn(0f, 1.35f).coerceAtMost(1f)
        val normMid = (rawMid / agcPeak).coerceIn(0f, 1.35f).coerceAtMost(1f)
        val normTreble = (rawTreble / agcPeak).coerceIn(0f, 1.35f).coerceAtMost(1f)
        val normEnergy = ((rmsEnergy * 2.8f + normBass * 0.4f + normMid * 0.35f) * 0.65f).coerceIn(0f, 1f)

        // Asymmetric attack/release smoothing
        smoothBass = smoothEnvelope(smoothBass, normBass, 0.58f, 0.22f)
        smoothMid = smoothEnvelope(smoothMid, normMid, 0.50f, 0.20f)
        smoothTreble = smoothEnvelope(smoothTreble, normTreble, 0.52f, 0.24f)
        smoothEnergy = smoothEnvelope(smoothEnergy, normEnergy, 0.35f, 0.14f)

        // 5. Normalized low-band spectral-flux + kick transient beat detector (150ms cooldown)
        val normFlux = fluxSum / agcPeak.coerceAtLeast(0.22f)
        var meanFlux = 0f
        for (i in 0 until fluxHistoryCount) meanFlux += fluxHistory[i]
        meanFlux = if (fluxHistoryCount > 0) meanFlux / fluxHistoryCount else 0f

        var varFlux = 0f
        for (i in 0 until fluxHistoryCount) {
            val d = fluxHistory[i] - meanFlux
            varFlux += d * d
        }
        val stdFlux = if (fluxHistoryCount > 1) sqrt(varFlux / fluxHistoryCount) else 0f

        fluxHistory[fluxHistoryIdx] = normFlux
        fluxHistoryIdx = (fluxHistoryIdx + 1) % HISTORY_FRAMES
        if (fluxHistoryCount < HISTORY_FRAMES) fluxHistoryCount++

        val sens = sensitivity.coerceIn(0.5f, 1.8f)
        val fluxThreshold = meanFlux + (1.25f / sens) * stdFlux + 0.14f
        val bassRise = normBass - prevBassEnergy
        prevBassEnergy = normBass

        val nowMs = System.currentTimeMillis()
        if (fluxHistoryCount >= 8 &&
            normBass > 0.22f &&
            (normFlux > fluxThreshold || bassRise > (0.14f / sens)) &&
            (nowMs - lastBeatTimeMs) >= 150L
        ) {
            lastBeatTimeMs = nowMs
            beatImpulse = 1.0f
            beatSequence++
        } else {
            beatImpulse *= 0.86f
            if (beatImpulse < 0.01f) beatImpulse = 0f
        }

        // 6. 64 Logarithmic spectrum bins (24 Hz .. ~18 kHz)
        val minFreq = 24.0
        val maxFreq = min(18000.0, sr * 0.48)
        for (i in 0 until SPECTRUM_BINS) {
            val f0 = minFreq * (maxFreq / minFreq).pow(i.toDouble() / SPECTRUM_BINS)
            val f1 = minFreq * (maxFreq / minFreq).pow((i + 1).toDouble() / SPECTRUM_BINS)
            val b0 = freqToBin(f0.toFloat(), binHz).coerceIn(1, HALF_FFT - 1)
            val b1 = freqToBin(f1.toFloat(), binHz).coerceIn(b0, HALF_FFT - 1)

            var peak = 0f
            for (b in b0..b1) {
                if (magnitudes[b] > peak) peak = magnitudes[b]
            }
            val valNorm = (peak / agcPeak).coerceIn(0f, 1f)
            smoothedBins[i] = smoothEnvelope(smoothedBins[i], valNorm, 0.56f, 0.22f)
            outputFrame[6 + i] = smoothedBins[i].toDouble()
        }

        outputFrame[0] = smoothBass.toDouble()
        outputFrame[1] = smoothMid.toDouble()
        outputFrame[2] = smoothTreble.toDouble()
        outputFrame[3] = smoothEnergy.toDouble()
        outputFrame[4] = beatImpulse.toDouble()
        outputFrame[5] = beatSequence.toDouble()

        return outputFrame.copyOf()
    }

    private fun freqToBin(freqHz: Float, binHz: Float): Int {
        return (freqHz / binHz).roundToInt().coerceIn(1, HALF_FFT - 1)
    }

    private fun averageRange(startBin: Int, endBin: Int): Float {
        if (endBin < startBin) return 0f
        var sum = 0f
        var count = 0
        for (b in startBin..endBin) {
            sum += magnitudes[b]
            count++
        }
        return if (count > 0) sum / count else 0f
    }

    private fun smoothEnvelope(
        current: Float,
        target: Float,
        attack: Float,
        release: Float
    ): Float {
        val alpha = if (target > current) attack else release
        return current + (target - current) * alpha
    }
}
