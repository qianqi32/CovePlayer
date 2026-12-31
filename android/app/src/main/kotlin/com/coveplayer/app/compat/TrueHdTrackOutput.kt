package com.coveplayer.app

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.extractor.Ac3Util
import androidx.media3.extractor.TrackOutput

// 部分 MP4 的单个样本含多组 TrueHD 访问单元。Media3 直通按每组 16 帧计时。
// 先验证整批边界，只有各组都有独立同步头时才拆包，避免半批输出或丢失尾部数据。
internal class TrueHdTrackOutput(delegate: TrackOutput) :
    BufferedTransformingTrackOutput(delegate, 4096) {
    private var rate = 0
    private val data = ParsableByteArray()
    override val transformEnabled get() = rate > 0
    override val transformedBuffer get() = inputBuffer

    override fun format(format: Format) {
        rate = if (format.sampleMimeType == MimeTypes.AUDIO_TRUEHD && format.drmInitData == null)
            format.sampleRate else 0
        delegate.format(format)
    }

    override fun transformSample(inputLength: Int, flags: Int) = inputLength

    override fun writeSample(timeUs: Long, flags: Int, size: Int, cryptoData: TrackOutput.CryptoData?) {
        if (cryptoData != null || flags and (C.BUFFER_FLAG_ENCRYPTED or C.BUFFER_FLAG_HAS_SUPPLEMENTAL_DATA) != 0 ||
            size < 32 * 4 || timeUs == C.TIME_UNSET) {
            return super.writeSample(timeUs, flags, size, cryptoData)
        }
        var pos = 0
        var frames = 0
        var samples = 0
        val starts = mutableListOf<Int>()
        while (pos + 4 <= size) {
            val length = ((inputBuffer[pos].toInt() and 15) * 256 + (inputBuffer[pos + 1].toInt() and 255)) * 2
            if (length < 4 || pos + length > size) break
            if (frames % 16 == 0) {
                if (length < 10) break
                val count = Ac3Util.parseTrueHdSyncframeAudioSampleCount(inputBuffer.copyOfRange(pos, pos + 10))
                if (count <= 0 || (samples != 0 && count != samples)) break
                samples = count
                starts.add(pos)
            }
            frames++
            pos += length
        }
        if (pos != size || frames % 16 != 0 || starts.size < 2) {
            return super.writeSample(timeUs, flags, size, cryptoData)
        }
        data.reset(inputBuffer, size)
        for ((index, start) in starts.withIndex()) {
            val length = (starts.getOrNull(index + 1) ?: size) - start
            delegate.sampleData(data, length)
            delegate.sampleMetadata(timeUs + index * 16L * samples * 1_000_000L / rate, flags, length, 0, null)
        }
    }
}
