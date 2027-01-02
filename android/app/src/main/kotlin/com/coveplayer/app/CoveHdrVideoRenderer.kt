package com.coveplayer.app

import android.content.Context
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.os.Handler
import androidx.media3.common.C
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
    private val context: Context,
    factory: MediaCodecAdapter.Factory,
    selector: MediaCodecSelector,
    joiningMs: Long,
    fallback: Boolean,
    handler: Handler,
    listener: VideoRendererEventListener,
    private val path: DvPlaybackPath,
) : MediaCodecVideoRenderer(context, path.p5.wrap(factory), selector, joiningMs, fallback, handler, listener, 50) {
    private var hevc = false
    private var requireDv: Format? = null
    private var inspectNativeP7 = false
    private val sei = HdrSei()
    private var writer: DvRpuWriter? = null
    private var level = 0
    private var hlg = false
    private var lastPeak: Int? = null
    private var lastAverage: Int? = null
    private var injected = 0L
    private var vividFrames = 0L

    private fun synthesisFormat(format: Format): Format? {
        val color = format.colorInfo ?: return null
        if (!hevc || !path.allowConversion || path.hdrMode == "original" || path.synthesisFailed ||
            format.cryptoType != C.CRYPTO_TYPE_NONE || format.sampleMimeType != MimeTypes.VIDEO_H265 ||
            MimeTypes.isDolbyVisionCodec(format.codecs, null) || color.colorSpace != C.COLOR_SPACE_BT2020 ||
            color.colorRange == C.COLOR_RANGE_FULL || path.conversion(format) != null) return null
        hlg = color.colorTransfer == C.COLOR_TRANSFER_HLG
        if (hlg && path.hdrMode !in listOf("hlg", "all")) return null
        if (!hlg && (color.colorTransfer != C.COLOR_TRANSFER_ST2084 || path.hdrMode == "hlg")) return null
        val main10 = format.codecs?.split('.')?.getOrNull(1)?.trimStart('A', 'B', 'C') == "2"
        val pixels = format.width.toLong() * format.height
        val fps = format.frameRate
        level = when {
            format.width <= 0 || format.height <= 0 || fps > 60.1f -> 0
            format.width <= 1280 && pixels <= 1280 * 720 && fps in 0f..30.1f -> if (fps <= 24.1f) 1 else 2
            format.width <= 1920 && pixels <= 1920 * 1080 -> when {
                fps in 0f..24.1f -> 3
                fps in 0f..30.1f -> 4
                else -> 5
            }
            format.width <= 3840 && pixels <= 3840 * 2160 -> when {
                fps in 0f..24.1f -> 6
                fps in 0f..30.1f -> 7
                fps in 0f..48.1f -> 8
                else -> 9
            }
            else -> 0
        }
        if (level == 0 || (color.lumaBitdepth != 10 && !(color.lumaBitdepth < 0 && main10)) ||
            !DoviBridge.isAvailable() || !DoviBridge.displaySupportsDolbyVision(context) ||
            !DoviBridge.supportsStream(8, level, format.width, format.height, fps)) {
            path.synthesisStatus = "Original HDR / capability"
            return null
        }
        writer = DvRpuWriter(hlg, color.hdrStaticInfo)
        path.synthesizing = true
        return format.buildUpon().setSampleMimeType(MimeTypes.VIDEO_DOLBY_VISION)
            .setCodecs("dvhe.08.%02d".format(java.util.Locale.ROOT, level)).build()
    }

    override fun getMediaFormat(format: Format, codecMimeType: String, codecMaxValues: CodecMaxValues,
        operatingRate: Float, deviceNeedsNoPostProcessWorkaround: Boolean, tunnelingAudioSessionId: Int): MediaFormat {
        val output = super.getMediaFormat(format, codecMimeType, codecMaxValues, operatingRate,
            deviceNeedsNoPostProcessWorkaround, tunnelingAudioSessionId)
        if (writer != null && format.sampleMimeType == MimeTypes.VIDEO_DOLBY_VISION) {
            val compatibility = if (hlg) 4 else 1
            output.setInteger(MediaFormat.KEY_PROFILE, MediaCodecInfo.CodecProfileLevel.DolbyVisionProfileDvheSt)
            output.setInteger(MediaFormat.KEY_LEVEL, 1 shl (level - 1))
            output.setInteger("bl_compatibility_id", compatibility)
            output.setByteBuffer("csd-2", ByteBuffer.wrap(dv8ConfigRecord(level, compatibility)))
            if (output.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                val size = output.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE)
                if (size in 1..Int.MAX_VALUE - 2048) output.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, size + 2048)
            }
        }
        return output
    }

    override fun onInputFormatChanged(formatHolder: FormatHolder): DecoderReuseEvaluation? {
        val format = checkNotNull(formatHolder.format)
        writer = null
        path.synthesizing = false
        if (!path.synthesisFailed) path.synthesisStatus = null
        path.dynamicHdr = null
        path.vividStatus = null
        vividFrames = 0
        injected = 0
        lastPeak = null
        lastAverage = null
        hevc = format.drmInitData == null && format.sampleMimeType == MimeTypes.VIDEO_H265
        val parts = format.codecs?.lowercase()?.split('.')
        val dv = if (format.drmInitData == null && parts?.firstOrNull() in listOf("dvhe", "dvh1"))
            parts?.getOrNull(1)?.toIntOrNull() else null
        if (dv == 5 && path.p5.eligible(format)) {
            requireDv = null
            inspectNativeP7 = false
            formatHolder.format = format.buildUpon().setSampleMimeType(MimeTypes.VIDEO_H265).build()
            return super.onInputFormatChanged(formatHolder)
        }
        inspectNativeP7 = dv == 7 && path.allowConversion && path.mode == DvConversionMode.DISABLED && DoviBridge.isAvailable()
        val convertedP8 = dv == 8 && path.conversion(format) != null
        requireDv = format.takeIf { dv == 5 || (dv == 7 && path.allowConversion) || convertedP8 }
        if (dv != null && requireDv != null &&
            !DoviBridge.supportsStream(dv, parts?.getOrNull(2)?.toIntOrNull(),
                format.width, format.height, format.frameRate)) {
            throw createRendererException(IllegalArgumentException("DV stream exceeds device capabilities"),
                format, PlaybackException.ERROR_CODE_DECODING_FORMAT_EXCEEDS_CAPABILITIES)
        }
        synthesisFormat(format)?.let {
            formatHolder.format = it
            requireDv = it
        }
        return super.onInputFormatChanged(formatHolder)
    }

    override fun onQueueInputBuffer(buffer: DecoderInputBuffer) {
        // 保留系统选轨能力，在首个样本交付前阻止未经处理的 HEVC 回退。
        if (path.p5.surface != null && !buffer.isEncrypted) path.p5.tracker.onAccessUnit(buffer.data, buffer.timeUs)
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
        if (hevc && !buffer.isEncrypted) {
            val data = buffer.data
            if (data != null) {
                sei.inspect(data)
                sei.type?.let { path.dynamicHdr = it }
                if (sei.type == "HDR Vivid") {
                    val min = sei.vividMin
                    path.vividStatus = if (min == null) "CUVA / unparsed" else {
                        vividFrames++
                        "CUVA / MaxRGB=$min,${sei.average},${sei.peak} / SEI=$vividFrames"
                    }
                }
                if (writer != null) synthesize(data, buffer.isKeyFrame)
            }
        }
        super.onQueueInputBuffer(buffer)
    }

    private fun synthesize(data: ByteBuffer, key: Boolean) {
        val generator = writer ?: return
        fun reject(reason: String): Nothing {
            path.synthesisStatus = "Original HDR / $reason"
            throw createRendererException(IllegalArgumentException("DV synthesis: $reason"), requireDv,
                PlaybackException.ERROR_CODE_DECODING_FAILED)
        }
        // 前缀 SEI 扫描在首个图像 NAL 处停止。帧尾也可能有 RPU，仅允许向确认无 RPU 的帧写入。
        if (!sei.picture || sei.hasRpu ||
            DoviBridge.checkKeyframeRpu(data, data.position(), data.limit()) != -1) reject("NAL")
        if (sei.type == "HDR Vivid") reject("CUVA")
        if (key) { lastPeak = null; lastAverage = null }
        if (sei.type == "HDR10+") {
            if (path.hdrMode == "hdr10" || hlg || sei.peak == null) reject("HDR10+")
            lastPeak = sei.peak
            lastAverage = sei.average
        }
        if (path.hdrMode == "hdr10Plus" && lastPeak == null) reject("no ST2094")
        val rpu = generator.generate(key || injected == 0L, lastPeak, lastAverage)
        if (!sei.replace(data, rpu)) reject("buffer")
        if ((injected == 0L || key) && DoviBridge.checkKeyframeRpu(data, data.position(), data.limit()) != 1) {
            reject("RPU")
        }
        injected++
        val label = when {
            hlg -> "HLG -> P8.4"
            lastPeak != null -> "HDR10+ -> P8.1"
            else -> "HDR10 -> P8.1"
        }
        path.synthesisStatus = "$label / synthetic RPU=$injected"
    }
}
