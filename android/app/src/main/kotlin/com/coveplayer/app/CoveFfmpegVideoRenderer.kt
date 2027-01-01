package com.coveplayer.app

import android.os.Handler
import android.view.Surface
import androidx.annotation.Keep
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.decoder.CryptoConfig
import androidx.media3.decoder.Decoder
import androidx.media3.decoder.DecoderException
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.decoder.VideoDecoderOutputBuffer
import androidx.media3.exoplayer.RendererCapabilities
import androidx.media3.exoplayer.video.DecoderVideoRenderer
import androidx.media3.exoplayer.video.VideoRendererEventListener
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.Executor
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

@Keep
internal object CoveVideoNative {
    val available by lazy {
        try {
            System.loadLibrary("cove_video")
            true
        } catch (failure: LinkageError) {
            android.util.Log.e("CoveVideo", "FFmpeg video unavailable", failure)
            false
        }
    }
    @JvmStatic external fun supports(name: String): Boolean
    @JvmStatic external fun open(name: String, extra: ByteArray, w: Int, h: Int, threads: Int): Long
    @JvmStatic external fun close(handle: Long)
    @JvmStatic external fun flush(handle: Long)
    @JvmStatic external fun send(handle: Long, data: ByteBuffer?, pts: Long, key: Boolean): Int
    @JvmStatic external fun receive(handle: Long, info: LongArray): Int
    @JvmStatic external fun rgba(handle: Long, dest: ByteBuffer, space: Int, full: Boolean): Boolean
    @JvmStatic external fun draw(surface: Surface, data: ByteBuffer, w: Int, h: Int): Boolean
    @JvmStatic external fun inputTensor(handle: Long, pixels: ByteBuffer, w: Int, h: Int,
        tensor: ByteBuffer, offset: Int, tw: Int, th: Int): Boolean
    @JvmStatic external fun outputTensor(handle: Long, tensor: ByteBuffer, tw: Int, th: Int,
        pixels: ByteBuffer, w: Int, h: Int): Boolean
}

@UnstableApi
internal class CoveFfmpegVideoRenderer(
    joiningMs: Long, handler: Handler, listener: VideoRendererEventListener,
    private val path: DvPlaybackPath,
) : DecoderVideoRenderer(joiningMs, handler, listener, 50) {
    companion object {
        // 普通播放双缓冲，插帧需同时持有待显示帧、源帧和中间帧。
        const val OUTPUTS = 2
        const val INTERPOLATED_OUTPUTS = 3

        fun fitsFrames(width: Int, height: Int, count: Int, budgetBytes: Int): Boolean =
            width in 1..4096 && height in 1..4096 && width.toLong() * height <= 4096 * 2160 &&
                width.toLong() * height * 4 * count <= budgetBytes

        fun codec(format: Format, budgetBytes: Int): String? {
            if (format.drmInitData != null || format.cryptoType != C.CRYPTO_TYPE_NONE ||
                format.rotationDegrees != 0 || format.pixelWidthHeightRatio != 1f ||
                format.colorInfo?.colorSpace == C.COLOR_SPACE_BT2020 ||
                format.colorInfo?.colorTransfer == C.COLOR_TRANSFER_ST2084 ||
                format.colorInfo?.colorTransfer == C.COLOR_TRANSFER_HLG ||
                MimeTypes.isDolbyVisionCodec(format.codecs, null) || format.width > 4096 ||
                format.height > 4096) return null
            if (format.width > 0 && format.height > 0 &&
                !fitsFrames(format.width, format.height, OUTPUTS, budgetBytes)) return null
            val name = when (format.sampleMimeType) {
                MimeTypes.VIDEO_H264 -> "h264"
                MimeTypes.VIDEO_H265 -> "hevc"
                MimeTypes.VIDEO_VP8 -> "vp8"
                MimeTypes.VIDEO_VP9 -> "vp9"
                MimeTypes.VIDEO_MPEG2 -> "mpeg2video"
                MimeTypes.VIDEO_MP4V -> "mpeg4"
                else -> return null
            }
            return name.takeIf { CoveVideoNative.available && CoveVideoNative.supports(it) }
        }
    }

    private var synthetic = false

    override fun getName() = "CoveFfmpegVideoRenderer"

    override fun supportsFormat(format: Format): Int {
        if (!MimeTypes.isVideo(format.sampleMimeType)) return RendererCapabilities.create(C.FORMAT_UNSUPPORTED_TYPE)
        val support = when {
            path.softwareFailed || codec(format, path.frameBudgetBytes) == null -> C.FORMAT_UNSUPPORTED_SUBTYPE
            path.preferSoftware || path.forceSoftware || path.interpolation?.eligible(format) == true -> C.FORMAT_HANDLED
            // 系统可处理的轨道优先交给 MediaCodec，缺少系统解码器时允许选择软解。
            else -> C.FORMAT_EXCEEDS_CAPABILITIES
        }
        return RendererCapabilities.create(support)
    }

    override fun createDecoder(format: Format, cryptoConfig: CryptoConfig?): FfmpegVideoDecoder {
        val name = codec(format, path.frameBudgetBytes) ?: throw DecoderException("Unsupported FFmpeg video format")
        if (cryptoConfig != null) throw DecoderException("Encrypted FFmpeg input")
        val interpolation = path.interpolation?.takeIf { it.eligible(format) }
        return FfmpegVideoDecoder(name, format, path.frameBudgetBytes, interpolation?.Session()) { synthetic = it }
    }

    // 插帧没有对应的压缩包，不能递减 Media3 的待处理输入包数量。
    override fun onProcessedOutputBuffer(presentationTimeUs: Long) {
        if (!synthetic) super.onProcessedOutputBuffer(presentationTimeUs)
        synthetic = false
    }

    // 仅向 PlayerView 的 Surface 输出，不向外暴露 YUV 平面。
    override fun setDecoderOutputMode(mode: Int) = Unit

    override fun renderOutputBufferToSurface(buffer: VideoDecoderOutputBuffer, surface: Surface) {
        try {
            if (!CoveVideoNative.draw(surface, checkNotNull(buffer.data), buffer.width, buffer.height)) {
                throw DecoderException("FFmpeg surface output failed")
            }
            if (buffer.decoderPrivate == 1L) path.interpolation?.displayed()
        } finally {
            buffer.release()
        }
    }
}

// FFmpeg 允许一个包产生零至多帧，不能使用要求输入输出一一对应的 SimpleDecoder。
@UnstableApi
internal class FfmpegVideoDecoder(
    private val codec: String,
    private val format: Format,
    private val frameBudgetBytes: Int,
    private val interpolation: FrameInterpolation.Session?,
    private val outputKind: (Boolean) -> Unit,
) :
    Decoder<DecoderInputBuffer, VideoDecoderOutputBuffer, DecoderException> {
    private class Input(val buffer: DecoderInputBuffer, val generation: Long)
    private val inputs = ArrayBlockingQueue<DecoderInputBuffer>(6)
    private val queued = ArrayBlockingQueue<Input>(6)
    private val outputCount = if (interpolation == null) CoveFfmpegVideoRenderer.OUTPUTS
        else CoveFfmpegVideoRenderer.INTERPOLATED_OUTPUTS
    private val outputs = ArrayBlockingQueue<VideoDecoderOutputBuffer>(outputCount)
    private val ready = ArrayBlockingQueue<VideoDecoderOutputBuffer>(outputCount)
    private var held: DecoderInputBuffer? = null
    @Volatile private var startUs = Long.MIN_VALUE
    @Volatile private var generation = 0L
    @Volatile private var released = false
    @Volatile private var error: DecoderException? = null
    @Volatile private var notifyInput: (() -> Unit)? = null
    @Volatile private var notifyOutput: (() -> Unit)? = null
    private val handle: Long

    init {
        repeat(inputs.remainingCapacity()) {
            inputs.add(DecoderInputBuffer(DecoderInputBuffer.BUFFER_REPLACEMENT_MODE_DIRECT))
        }
        repeat(outputs.remainingCapacity()) {
            outputs.add(VideoDecoderOutputBuffer { buffer -> outputs.add(buffer) })
        }
        val extra = ByteArrayOutputStream().apply { format.initializationData.forEach { write(it) } }
        handle = CoveVideoNative.open(codec, extra.toByteArray(), format.width, format.height,
            Runtime.getRuntime().availableProcessors())
        if (handle == 0L) throw DecoderException("FFmpeg open failed: $codec")
        thread(name = "CoveVideo-$codec", isDaemon = true) {
            try {
                decode()
            } catch (failure: Exception) {
                error = DecoderException("FFmpeg $codec decode failed", failure)
                notifyOutput?.invoke()
            } finally {
                try { interpolation?.close() } finally { CoveVideoNative.close(handle) }
            }
        }
    }

    override fun getName() = "ffmpeg-$codec"
    override fun setOutputStartTimeUs(timeUs: Long) { startUs = timeUs }
    override fun setCallback(callback: Decoder.Callback, executor: Executor) {
        notifyInput = { executor.execute { if (!released) callback.onInputBufferAvailable() } }
        notifyOutput = { executor.execute { if (!released) callback.onOutputBufferAvailable() } }
    }

    override fun dequeueInputBuffer(): DecoderInputBuffer? {
        error?.let { throw it }
        return inputs.poll()?.also { it.clear(); held = it }
    }

    override fun queueInputBuffer(input: DecoderInputBuffer) {
        error?.let { throw it }
        held = null
        queued.add(Input(input, generation))
    }

    override fun dequeueOutputBuffer(): VideoDecoderOutputBuffer? {
        error?.let { throw it }
        return ready.poll()?.also { outputKind(it.decoderPrivate == 1L) }
    }

    @Synchronized override fun flush() {
        generation++
        held?.let { inputs.add(it) }
        held = null
        while (true) inputs.add((queued.poll() ?: break).buffer)
        while (true) (ready.poll() ?: break).release()
    }

    override fun release() {
        released = true
        flush()
    }

    @Synchronized private fun publish(buffer: VideoDecoderOutputBuffer, epoch: Long) {
        if (epoch == generation && !released) {
            ready.add(buffer)
            notifyOutput?.invoke()
        } else buffer.release()
    }

    private fun decode() {
        var epoch = generation
        var skipped = 0
        val info = LongArray(3)
        while (!released) {
            val input = queued.poll(100, TimeUnit.MILLISECONDS) ?: continue
            val packet = input.buffer
            try {
                if (input.generation != generation) continue
                if (epoch != input.generation) {
                    CoveVideoNative.flush(handle)
                    interpolation?.reset()
                    epoch = input.generation
                    skipped = 0
                }
                val data = if (packet.isEndOfStream) null else checkNotNull(packet.data).slice()
                val result = CoveVideoNative.send(handle, data, packet.timeUs, packet.isKeyFrame)
                check(result >= 0) { "avcodec_send_packet=$result" }
            } finally {
                inputs.add(packet)
                if (!released) notifyInput?.invoke()
            }
            while (!released && epoch == generation) {
                val result = CoveVideoNative.receive(handle, info)
                if (result == 0) break
                check(result > 0) { "avcodec_receive_frame=$result" }
                if (result == 1 && info[0] < startUs) { skipped++; continue }
                val output = outputs.take()
                output.clear()
                output.decoderPrivate = 0L
                output.skippedOutputBufferCount = skipped
                skipped = 0
                if (result == 2) {
                    output.addFlag(C.BUFFER_FLAG_END_OF_STREAM)
                    publish(output, epoch)
                    break
                }
                val width = info[1].toInt()
                val height = info[2].toInt()
                // 容器可能不声明尺寸，解码后也可能切换分辨率。
                if (!CoveFfmpegVideoRenderer.fitsFrames(width, height, outputCount, frameBudgetBytes)) {
                    throw DecoderException("FFmpeg frame exceeds memory budget: $width x $height")
                }
                output.init(info[0], C.VIDEO_OUTPUT_MODE_SURFACE_YUV, null)
                output.initForPrivateFrame(width, height)
                output.format = format
                val size = width * height * 4
                val pixels = output.data?.takeIf { it.capacity() >= size } ?: try {
                    ByteBuffer.allocateDirect(size)
                } catch (failure: OutOfMemoryError) {
                    throw DecoderException("FFmpeg frame allocation failed", failure)
                }
                output.data = pixels
                val space = when (format.colorInfo?.colorSpace) {
                    C.COLOR_SPACE_BT601 -> 5
                    C.COLOR_SPACE_BT709 -> 1
                    else -> if (height > 576) 1 else 5
                }
                check(CoveVideoNative.rgba(handle, pixels, space, format.colorInfo?.colorRange == C.COLOR_RANGE_FULL))
                if (epoch == generation && !released) {
                    interpolation?.process(handle, output, outputs::take) { publish(it, epoch) }
                }
                publish(output, epoch)
            }
        }
    }
}
