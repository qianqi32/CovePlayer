package com.coveplayer.app

import android.content.Context
import android.net.Uri
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi

// 从平台通道读取一次，扩展解码器回退时沿用同一份配置。避免在 toString 中展开请求头。
@UnstableApi
internal class Media3PlaybackConfig(
    val context: Context,
    val sessionId: String,
    val url: String,
    val sourceMimeType: String?,
    val itemId: String,
    val title: String,
    val subtitle: String?,
    val artworkUri: String?,
    val reportContext: PlaybackReportContext?,

    val headers: Map<String, String>,
    val mediaHeaders: Map<String, String>,
    val ignoreInvalidCertificates: Boolean,
    val mediaProxyRoute: CoveMediaProxyRoute,

    val subtitles: List<ExternalSubtitle>,
    val subtitlePolicy: NativeSubtitlePlaybackPolicy,
    val subtitleDelayMilliseconds: Long,
    val initialPositionMs: Long,

    val bufferPreset: String,
    val startupSpeedProfile: String,
    val startupBufferSeconds: Int,
    val hlsPrefetchEnabled: Boolean,

    val videoDecoderPreference: String,
    val audioDecoderPreference: String,
    val mediaSessionEnabled: Boolean,
    val normalizeMovies: Boolean,
    val boostDialogue: Boolean,
    val exoLibassEnabled: Boolean,
    val videoProcessing: Map<*, *>?,

    val streamingCacheSizeBytes: Long,
    val clearCacheAfterPlayback: Boolean,
    val bufferTimeLimitSeconds: Int,
    val bufferByteLimit: Int,

    val audioOutputMode: String,
    val musicSoundEnabled: Boolean,
    val isMusic: Boolean,
    val musicBandGains: List<Int>,
    val musicBassBoost: Int,
    val musicSpatialAudio: Boolean,
    val musicChannelMode: String,
    val musicBalance: Int,
    val musicPreampDb: Int,
    val musicSkipSilence: Boolean,

    val initialSpeed: Double,
    val initialResizeMode: String,
    val initialSeekMode: String,
    val initialAudioStreamIndex: Int?,
    val initialSubtitleStreamIndex: Int?,
    val initialSubtitleDisabled: Boolean,

    val offlineCacheKey: String?,
    val streamingCacheScopeKey: String?,
    val offlineOnly: Boolean,
    val isLive: Boolean,
) {
    val hlsSource = isHlsSource(url, sourceMimeType)
    val dashSource = isDashSource(url, sourceMimeType)
    val adaptiveSource = hlsSource || dashSource
    val remoteTs = sourceMimeType == MimeTypes.VIDEO_MP2T && !adaptiveSource &&
        !isLive && !offlineOnly && offlineCacheKey == null
    val normalize = normalizeMovies && !isMusic
}

internal fun isHlsSource(url: String, mimeType: String?): Boolean {
    val normalizedMime = mimeType?.trim()?.lowercase()
    if (normalizedMime == "application/x-mpegurl" ||
        normalizedMime == "application/vnd.apple.mpegurl" ||
        normalizedMime == "audio/mpegurl") {
        return true
    }
    val uri = Uri.parse(url)
    val path = uri.path.orEmpty()
    if (path.endsWith(".m3u8", ignoreCase = true) ||
        path.endsWith(".m3u", ignoreCase = true)) return true
    return uri.queryParameterNames.any { name ->
        val value = uri.getQueryParameter(name)?.lowercase().orEmpty()
        name.equals("format", ignoreCase = true) &&
            value in setOf("hls", "m3u8", "mpegurl")
    }
}

internal fun isDashSource(url: String, mimeType: String?): Boolean {
    val normalizedMime = mimeType?.trim()?.lowercase()
    if (normalizedMime == "application/dash+xml") return true
    val uri = Uri.parse(url)
    if (uri.path.orEmpty().endsWith(".mpd", ignoreCase = true)) return true
    return uri.queryParameterNames.any { name ->
        val value = uri.getQueryParameter(name)?.lowercase().orEmpty()
        name.equals("format", ignoreCase = true) &&
            value in setOf("dash", "mpd", "mpeg-dash")
    }
}
