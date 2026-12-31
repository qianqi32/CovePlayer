package com.coveplayer.app

import android.content.Context
import android.os.Handler
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.exoplayer.audio.ForwardingAudioSink
import androidx.media3.common.audio.ChannelMixingAudioProcessor
import androidx.media3.common.audio.ChannelMixingMatrix
import androidx.media3.exoplayer.audio.DefaultAudioSink
import androidx.media3.decoder.ffmpeg.FfmpegAudioRenderer
import androidx.media3.decoder.ffmpeg.FfmpegLibrary
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.audio.AudioRendererEventListener
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.media3.exoplayer.mediacodec.MediaCodecInfo
import androidx.media3.common.util.UnstableApi
import java.util.ArrayList

/**
 * 在系统 MediaCodec 之外提供 Media3 FFmpeg 音频回退。
 *
 * 只手动加入音频扩展，避免该 AAR 内实验性视频渲染器改变 Cove 现有的视频路径。
 */
@UnstableApi
internal class Media3FfmpegRenderersFactory(
    context: Context,
    private val audioDecoderPreference: String,
    private val boostDialogue: Boolean,
    private val normalizeMovies: Boolean,
    private val gain: VolumeGainProcessor,
    private val needsPcm: () -> Boolean,
    private val path: DvPlaybackPath,
) : DefaultRenderersFactory(context) {
    override fun buildVideoRenderers(
        context: Context,
        extensionRendererMode: Int,
        mediaCodecSelector: MediaCodecSelector,
        enableDecoderFallback: Boolean,
        eventHandler: Handler,
        eventListener: androidx.media3.exoplayer.video.VideoRendererEventListener,
        allowedVideoJoiningTimeMs: Long,
        out: ArrayList<Renderer>,
    ) {
        out.add(CoveHdrVideoRenderer(context, codecAdapterFactory, mediaCodecSelector,
            allowedVideoJoiningTimeMs, enableDecoderFallback, eventHandler, eventListener, path))
    }

    override fun buildAudioSink(
        context: Context,
        enableFloatOutput: Boolean,
        enableAudioOutputPlaybackParams: Boolean,
    ): AudioSink? {
        val builder = DefaultAudioSink.Builder(context)
        if (boostDialogue) builder.setAudioProcessors(arrayOf(dialogueMixer(), gain))
        else builder.setAudioProcessors(arrayOf(gain))
        fun reject(format: Format): Boolean {
            val mime = format.sampleMimeType
            if (boostDialogue || normalizeMovies) return mime != MimeTypes.AUDIO_RAW
            return needsPcm() && mime in setOf("audio/ac3", "audio/eac3", "audio/eac3-joc", "audio/true-hd", "audio/vnd.dts", "audio/vnd.dts.hd", "audio/vnd.dts.uhd")
        }
        return object : ForwardingAudioSink(builder.build()) {
            override fun supportsFormat(format: Format): Boolean =
                !reject(format) && super.supportsFormat(format)

            override fun getFormatOffloadSupport(format: Format) =
                if (reject(format)) androidx.media3.exoplayer.audio.AudioOffloadSupport.DEFAULT_UNSUPPORTED
                else super.getFormatOffloadSupport(format)

            override fun getFormatSupport(format: Format): Int =
                if (!reject(format)) super.getFormatSupport(format)
                else AudioSink.SINK_FORMAT_UNSUPPORTED
        }
    }

    private fun dialogueMixer(): ChannelMixingAudioProcessor {
        val mixer = ChannelMixingAudioProcessor()
        for (count in 1..DownmixMatrices.MAX_MIXING_CHANNELS) {
            val stereo = DownmixMatrices.stereoCoefficients(count, centerBoostDb = 6, normalize = true)
            val coefficients = stereo ?: DownmixMatrices.identityCoefficients(count)
            mixer.putChannelMixingMatrix(ChannelMixingMatrix(count, if (stereo == null) count else 2, coefficients))
        }
        return mixer
    }

    override fun buildAudioRenderers(
        context: Context,
        extensionRendererMode: Int,
        mediaCodecSelector: MediaCodecSelector,
        enableDecoderFallback: Boolean,
        audioSink: AudioSink,
        eventHandler: Handler,
        eventListener: AudioRendererEventListener,
        out: ArrayList<Renderer>,
    ) {
        val ffmpegAvailable = FfmpegLibrary.isAvailable()
        val preferSoftware = audioDecoderPreference == "preferSoftware"
        if (ffmpegAvailable && preferSoftware) {
            out.add(FfmpegAudioRenderer(eventHandler, eventListener, audioSink))
        }

        // 禁止父类自动插入 AAR 中的其他扩展，保留 Cove 当前的视频渲染顺序。
        super.buildAudioRenderers(
            context,
            EXTENSION_RENDERER_MODE_OFF,
            mediaCodecSelector,
            true,
            audioSink,
            eventHandler,
            eventListener,
            out,
        )

        if (ffmpegAvailable && !preferSoftware) {
            out.add(FfmpegAudioRenderer(eventHandler, eventListener, audioSink))
        }
    }
}

@UnstableApi
internal fun videoCodecs(codecs: List<MediaCodecInfo>, mode: String): List<MediaCodecInfo> = when (mode) {
    "hardwareOnly" -> codecs.filterNot { it.softwareOnly }
    "preferSoftware" -> codecs.sortedByDescending { it.softwareOnly }
    else -> codecs.sortedByDescending { it.hardwareAccelerated }
}
