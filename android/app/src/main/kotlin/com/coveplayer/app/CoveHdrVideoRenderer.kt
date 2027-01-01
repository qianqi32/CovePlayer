package com.coveplayer.app

import android.content.Context
import android.os.Handler
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.util.UnstableApi
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.exoplayer.DecoderReuseEvaluation
import androidx.media3.exoplayer.FormatHolder
import androidx.media3.exoplayer.mediacodec.MediaCodecAdapter
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.media3.exoplayer.video.MediaCodecVideoRenderer
import androidx.media3.exoplayer.video.VideoRendererEventListener
import java.nio.ByteBuffer

@UnstableApi
internal class CoveHdrVideoRenderer(
    context: Context,
    factory: MediaCodecAdapter.Factory,
    selector: MediaCodecSelector,
    joiningMs: Long,
    fallback: Boolean,
    handler: Handler,
    listener: VideoRendererEventListener,
    private val path: DvPlaybackPath,
) : MediaCodecVideoRenderer(context, factory, selector, joiningMs, fallback, handler, listener, 50) {
    private var hevc = false
    private var requireDv: Format? = null
    private var inspectNativeP7 = false

    override fun onInputFormatChanged(formatHolder: FormatHolder): DecoderReuseEvaluation? {
        val format = checkNotNull(formatHolder.format)
        path.dynamicHdr = null
        hevc = format.drmInitData == null && format.sampleMimeType == MimeTypes.VIDEO_H265
        val parts = format.codecs?.lowercase()?.split('.')
        val dv = if (format.drmInitData == null && parts?.firstOrNull() in listOf("dvhe", "dvh1"))
            parts?.getOrNull(1)?.toIntOrNull() else null
        inspectNativeP7 = dv == 7 && path.allowConversion && path.mode == DvConversionMode.DISABLED && DoviBridge.isAvailable()
        val converted = path.convertedTrack?.convertedFormat
        val convertedP8 = dv == 8 && converted != null && converted.id == format.id
        requireDv = format.takeIf { dv == 5 || (dv == 7 && path.allowConversion) || convertedP8 }
        if (dv != null && requireDv != null &&
            !DoviBridge.supportsStream(dv, parts?.getOrNull(2)?.toIntOrNull(),
                format.width, format.height, format.frameRate)) {
            throw createRendererException(IllegalArgumentException("DV stream exceeds device capabilities"),
                format, PlaybackException.ERROR_CODE_DECODING_FORMAT_EXCEEDS_CAPABILITIES)
        }
        return super.onInputFormatChanged(formatHolder)
    }

    override fun onQueueInputBuffer(buffer: DecoderInputBuffer) {
        // 保留系统选轨能力，在首个样本交付前阻止未经处理的 HEVC 回退。
        val dv = requireDv
        if (dv != null && codecInfo?.mimeType == MimeTypes.VIDEO_H265) {
            throw createRendererException(IllegalStateException("DV decoder unavailable"), dv,
                PlaybackException.ERROR_CODE_DECODING_FORMAT_UNSUPPORTED)
        }
        if (inspectNativeP7 && dv != null && !buffer.isEncrypted && buffer.isKeyFrame) {
            buffer.data?.let { bytes ->
                val status = DoviBridge.checkKeyframeRpu(bytes, bytes.position(), bytes.limit())
                if (status < 0) {
                    val reason = if (status == -1) "Missing P7 keyframe RPU" else "Invalid P7 RPU"
                    throw createRendererException(DoviConvertingTrackOutput.InvalidDvRpu(reason),
                        dv, PlaybackException.ERROR_CODE_DECODING_FAILED)
                }
            }
        }
        if (hevc && !buffer.isEncrypted && buffer.isKeyFrame && path.dynamicHdr == null) {
            buffer.data?.let { path.dynamicHdr = dynamicMetadata(it) }
        }
        super.onQueueInputBuffer(buffer)
    }

    // 仅查看首个图像之前的前缀 SEI，保留原始字节和读写位置交给系统解码器。
    private fun dynamicMetadata(data: ByteBuffer): String? {
        val end = minOf(data.limit(), data.position() + 65536)
        fun byte(i: Int) = data.get(i).toInt() and 255
        var i = data.position()
        while (i + 7 < end) {
            if (byte(i++) != 0 || byte(i) != 0 || byte(i + 1) != 1) continue
            val nal = (byte(i + 2) shr 1) and 63
            if (nal <= 31) break
            if (nal != 39) continue
            var p = i + 4
            while (p + 2 < end && byte(p) != 128) {
                var type = 0
                while (p < end && byte(p) == 255) { type += 255; p++ }
                if (p >= end) break
                type += byte(p++)
                var size = 0
                while (p < end && byte(p) == 255) { size += 255; p++ }
                if (p >= end) break
                size += byte(p++)
                if (p + size > end) break
                if (type == 4 && size >= 6) {
                    if (byte(p) == 0x26 && byte(p + 1) == 0 && byte(p + 2) == 4 &&
                        byte(p + 3) == 0 && byte(p + 4) == 5) return "HDR Vivid"
                    if (size >= 7 && byte(p) == 0xb5 && byte(p + 1) == 0 && byte(p + 2) == 0x3c &&
                        byte(p + 3) == 0 && byte(p + 4) == 1 && byte(p + 5) == 4) return "HDR10+"
                }
                p += size
            }
        }
        return null
    }
}
