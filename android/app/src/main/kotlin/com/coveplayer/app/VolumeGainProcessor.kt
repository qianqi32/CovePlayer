package com.coveplayer.app

import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor.AudioFormat
import androidx.media3.common.audio.BaseAudioProcessor
import androidx.media3.common.util.UnstableApi
import java.nio.ByteBuffer
import kotlin.math.abs
import kotlin.math.pow
import kotlin.math.tanh
import kotlin.math.roundToInt

internal fun softLimit(value: Double): Double =
    if (abs(value) <= 0.85) value else Math.copySign(0.85 + 0.15 * tanh((abs(value) - 0.85) / 0.15), value)

@UnstableApi
internal class VolumeGainProcessor : BaseAudioProcessor() {
    var limitDownmix = false
    @Volatile private var gain = 1.0

    fun setGain(db: Int) {
        gain = 10.0.pow(db.coerceIn(0, 12) / 20.0)
    }

    override fun onConfigure(inputAudioFormat: AudioFormat): AudioFormat =
        if (inputAudioFormat.encoding == C.ENCODING_PCM_16BIT) inputAudioFormat else AudioFormat.NOT_SET

    override fun queueInput(inputBuffer: ByteBuffer) {
        // 管线排空时输入和初始输出可能是同一个 EMPTY_BUFFER，不能对自身执行 put。
        if (!inputBuffer.hasRemaining()) return
        val output = replaceOutputBuffer(inputBuffer.remaining())
        val factor = gain
        if (factor == 1.0 && !limitDownmix) {
            output.put(inputBuffer)
        } else {
            while (inputBuffer.hasRemaining()) {
                val sample = inputBuffer.short * factor
                val limited = softLimit(sample / 32768.0) * 32767.0
                output.putShort(limited.roundToInt().toShort())
            }
        }
        output.flip()
    }
}
