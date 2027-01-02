package com.coveplayer.app

import android.content.Context
import androidx.media3.common.Format
import androidx.media3.common.PlaybackException
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlaybackException

internal enum class VideoFallback(val stage: String) {
    PROFILE_5("decoder"),
    ORIGINAL_HDR("original-hdr"),
    DV81("dv-DV81"),
    HEVC_STRIP("dv-HEVC_STRIP"),
    MEDIACODEC("mediacodec"),
    FFMPEG("ffmpeg-video"),
}

@UnstableApi
internal class DvPlaybackPath(context: Context) {
    val p5 = DvP5Adapter()
    @Volatile var mode = DoviBridge.getConversionMode(context)
    private val convertedTracks = mutableMapOf<String?, DoviConvertingTrackOutput>()

    @Synchronized fun recordConversion(sourceMode: DvConversionMode, track: DoviConvertingTrackOutput) {
        if (sourceMode == mode) convertedTracks[track.convertedFormat?.id] = track
    }

    @Synchronized fun conversion(format: Format?): DoviConvertingTrackOutput? {
        if (format == null) return null
        val track = convertedTracks[format.id] ?: return null
        val converted = track.convertedFormat ?: return null
        return track.takeIf { converted.codecs == format.codecs && converted.sampleMimeType == format.sampleMimeType }
    }

    @Synchronized fun retryConversion(next: DvConversionMode) {
        mode = next
        convertedTracks.clear()
    }

    @Volatile var dynamicHdr: String? = null
    var allowConversion = true
    var hdrMode = "original"
    @Volatile var synthesizing = false
    @Volatile var synthesisFailed = false
    @Volatile var synthesisStatus: String? = null
    @Volatile var vividStatus: String? = null
    var preferSoftware = false
    var interpolation: FrameInterpolation? = null
    @Volatile var forceSoftware = false
    @Volatile var softwareFailed = false
    var fallbackReason: String? = null
    var frameBudgetBytes = 0
        private set

    fun updateFrameBudget(context: Context) {
        frameBudgetBytes = memoryBoundBytes(context, Int.MAX_VALUE)
    }

    fun decoderFallback(
        context: Context,
        error: PlaybackException,
        offlineOnly: Boolean,
        extensions: Boolean,
        videoDecoderPreference: String,
    ): VideoFallback? {
        val failed = (error as? ExoPlaybackException)?.rendererFormat
        val invalidRpu = generateSequence<Throwable>(error) { it.cause }
            .filterIsInstance<DoviConvertingTrackOutput.InvalidDvRpu>().firstOrNull()
        val videoError = failed != null && failed.drmInitData == null &&
            error.errorCode in setOf(PlaybackException.ERROR_CODE_DECODER_INIT_FAILED,
                PlaybackException.ERROR_CODE_DECODING_FAILED,
                PlaybackException.ERROR_CODE_DECODING_FORMAT_UNSUPPORTED,
                PlaybackException.ERROR_CODE_DECODING_FORMAT_EXCEEDS_CAPABILITIES)
        if (videoError && failed?.codecs?.let {
                it.startsWith("dvhe.05", true) || it.startsWith("dvh1.05", true)
            } == true && !offlineOnly) {
            return VideoFallback.PROFILE_5
        }
        if (!extensions) return null
        val renderer = (error as? ExoPlaybackException)?.rendererName
        if (synthesizing && !synthesisFailed && renderer == "MediaCodecVideoRenderer") {
            synthesisFailed = true
            synthesizing = false
            if (synthesisStatus?.startsWith("Original HDR") != true) {
                synthesisStatus = "Original HDR / decoder"
            }
            return VideoFallback.ORIGINAL_HDR
        }
        val nativeP7 = videoError && failed?.codecs?.let {
            it.startsWith("dvhe.07", true) || it.startsWith("dvh1.07", true)
        } == true
        val convertedFailure = invalidRpu != null || (videoError && conversion(failed) != null)
        val next = when {
            !allowConversion -> null
            mode == DvConversionMode.DISABLED && nativeP7 && invalidRpu != null ->
                DvConversionMode.HEVC_STRIP
            mode == DvConversionMode.DISABLED && nativeP7 -> DoviBridge.getDv7FallbackMode(context)
            mode == DvConversionMode.DV81 && convertedFailure -> DvConversionMode.HEVC_STRIP
            else -> null
        }
        if (next != null) {
            fallbackReason = invalidRpu?.message ?: error.errorCodeName
            retryConversion(next)
            return if (next == DvConversionMode.DV81) VideoFallback.DV81 else VideoFallback.HEVC_STRIP
        }
        if (!videoError || failed == null || videoDecoderPreference == "hardwareOnly" || softwareFailed) return null
        if (renderer == "CoveFfmpegVideoRenderer") {
            if (forceSoftware) return null
            softwareFailed = true
            interpolation?.decoderFailed()
            return VideoFallback.MEDIACODEC
        }
        if (forceSoftware || CoveFfmpegVideoRenderer.codec(failed, frameBudgetBytes) == null) return null
        forceSoftware = true
        return VideoFallback.FFMPEG
    }
}
