package com.vybe.music.vybe_music.audio

import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.audio.TeeAudioProcessor
import java.nio.ByteBuffer

/**
 * Intercepts decoded PCM samples directly from ExoPlayer's AudioSink pipeline
 * via Media3's TeeAudioProcessor. When no listener is attached (visualizer hidden,
 * app backgrounded, or screen off), handleBuffer performs a single null check
 * and returns immediately with zero allocations.
 */
@OptIn(UnstableApi::class)
class VybeAudioBufferSink : TeeAudioProcessor.AudioBufferSink {

    fun interface PcmListener {
        fun onPcmBuffer(
            buffer: ByteBuffer,
            sampleRateHz: Int,
            channelCount: Int,
            encoding: Int
        )
    }

    @Volatile
    var sampleRateHz: Int = 44100
        private set

    @Volatile
    var channelCount: Int = 2
        private set

    @Volatile
    var encoding: Int = C.ENCODING_PCM_16BIT
        private set

    @Volatile
    var pcmListener: PcmListener? = null

    @Volatile
    var onFormatChanged: ((Int, Int) -> Unit)? = null

    override fun flush(sampleRateHz: Int, channelCount: Int, encoding: Int) {
        this.sampleRateHz = if (sampleRateHz > 0) sampleRateHz else 44100
        this.channelCount = if (channelCount > 0) channelCount else 2
        this.encoding = encoding
        onFormatChanged?.invoke(this.sampleRateHz, this.channelCount)
    }

    override fun handleBuffer(buffer: ByteBuffer) {
        val listener = pcmListener ?: return
        if (!buffer.hasRemaining()) return
        listener.onPcmBuffer(buffer, sampleRateHz, channelCount, encoding)
    }
}

