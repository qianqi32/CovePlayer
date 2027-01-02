package com.coveplayer.app

import android.content.Context
import androidx.media3.common.util.UnstableApi
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import androidx.media3.ui.PlayerView

@UnstableApi
internal class Media3ViewFactory(
    private val media3Player: Media3Player,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val parameters = args as? Map<*, *> ?: emptyMap<String, Any>()
        val url = parameters["url"] as? String ?: ""
        val itemId = parameters["itemId"] as? String ?: ""
        val sessionId = parameters["sessionId"] as? String ?: ""
        val sourceMimeType = parameters["sourceMimeType"] as? String
        val title = parameters["title"] as? String ?: "未命名媒体"
        val subtitle = parameters["subtitle"] as? String
        val artworkUri = parameters["artworkUri"] as? String
        val reportContext = (parameters["reportContext"] as? Map<*, *>)?.let {
            PlaybackReportContext(
                serverUrl = it["serverUrl"] as? String ?: "",
                isPlex = it["isPlex"] as? Boolean ?: false,
                isEmby = it["isEmby"] as? Boolean ?: false,
                token = it["token"] as? String ?: "",
                deviceId = it["deviceId"] as? String ?: "",
                itemId = it["itemId"] as? String ?: itemId,
                mediaSourceId = it["mediaSourceId"] as? String ?: "",
                playSessionId = it["playSessionId"] as? String ?: "",
                playMethod = it["playMethod"] as? String ?: "DirectStream",
                liveStreamId = it["liveStreamId"] as? String ?: "",
                audioStreams = it.reportableMediaStreams("audioStreams"),
                subtitleStreams = it.reportableMediaStreams("subtitleStreams"),
            )
        }
        val startPositionMs = (parameters["startPositionMs"] as? Number)?.toLong() ?: 0L
        val bufferPreset = parameters["bufferPreset"] as? String ?: "balanced"
        val startupSpeedProfile = parameters["startupSpeedProfile"] as? String ?: "smart"
        val startupBufferSeconds = (parameters["startupBufferSeconds"] as? Number)?.toInt() ?: 0
        val hlsPrefetchEnabled = parameters["hlsPrefetchEnabled"] as? Boolean ?: false
        val videoDecoderPreference =
            parameters["videoDecoderPreference"] as? String ?: "automatic"
        val audioDecoderPreference =
            parameters["audioDecoderPreference"] as? String ?: "automatic"
        val mediaSessionEnabled = parameters["mediaSessionEnabled"] as? Boolean ?: true
        val normalizeMovies = parameters["normalizeMovies"] == true
        val boostDialogue = parameters["boostDialogue"] == true
        val exoLibassEnabled = parameters["exoLibassEnabled"] as? Boolean ?: true
        val videoProcessing = parameters["videoProcessing"] as? Map<*, *>
        val streamingCacheSizeBytes =
            (parameters["streamingCacheSizeBytes"] as? Number)?.toLong() ?: 0L
        media3Player.warmStreaming(context, streamingCacheSizeBytes)
        val clearCacheAfterPlayback =
            parameters["clearCacheAfterPlayback"] as? Boolean ?: false
        val bufferTimeLimitSeconds =
            (parameters["bufferTimeLimitSeconds"] as? Number)?.toInt() ?: 60
        val bufferByteLimit =
            (parameters["bufferByteLimit"] as? Number)?.toInt() ?: 64 * 1024 * 1024
        val audioOutputMode = parameters["audioOutputMode"] as? String ?: "automatic"
        val subtitleScale = (parameters["subtitleScale"] as? Number)?.toFloat() ?: 1f
        val subtitleBold = parameters["subtitleBold"] as? Boolean ?: false
        val subtitleBottomPadding = (parameters["subtitleBottomPadding"] as? Number)?.toFloat() ?: .08f
        val subtitleTopPadding = (parameters["subtitleTopPadding"] as? Number)?.toFloat() ?: .05f
        val subtitleBackgroundColor = (parameters["subtitleBackgroundColor"] as? Number)?.toInt() ?: -16777216
        val subtitleBackgroundOpacity = (parameters["subtitleBackgroundOpacity"] as? Number)?.toFloat() ?: 0f
        val subtitleDelayMilliseconds =
            (parameters["subtitleDelayMilliseconds"] as? Number)?.toLong() ?: 0L
        val subtitleColor = (parameters["subtitleColor"] as? Number)?.toInt() ?: -1
        val subtitleOpacity = (parameters["subtitleOpacity"] as? Number)?.toFloat() ?: 1f
        val subtitleOutlineSize = (parameters["subtitleOutlineSize"] as? Number)?.toFloat() ?: 2.5f
        val subtitleShadowOffset = (parameters["subtitleShadowOffset"] as? Number)?.toFloat() ?: 1f
        val subtitlePolicy = NativeSubtitlePlaybackPolicy.from(parameters["subtitlePolicy"])
        val musicSoundEnabled = parameters["musicSoundEnabled"] as? Boolean ?: false
        val isMusic = parameters["isMusic"] as? Boolean ?: false
        val isLive = parameters["isLive"] as? Boolean ?: false
        val musicBandGains = (parameters["musicBandGains"] as? List<*>)
            ?.map { (it as? Number)?.toInt() ?: 0 } ?: listOf(0, 0, 0, 0, 0)
        val musicBassBoost = (parameters["musicBassBoost"] as? Number)?.toInt() ?: 0
        val musicSpatialAudio = parameters["musicSpatialAudio"] as? Boolean ?: false
        val musicChannelMode = parameters["musicChannelMode"] as? String ?: "stereo"
        val musicBalance = (parameters["musicBalance"] as? Number)?.toInt() ?: 0
        val musicPreampDb = (parameters["musicPreampDb"] as? Number)?.toInt() ?: 0
        val musicSkipSilence = parameters["musicSkipSilence"] as? Boolean ?: false
        val initialSpeed = (parameters["initialSpeed"] as? Number)?.toDouble() ?: 1.0
        val initialResizeMode = parameters["initialResizeMode"] as? String ?: "fit"
        val initialSeekMode = parameters["initialSeekMode"] as? String ?: "precise"
        val initialAudioStreamIndex = (parameters["initialAudioStreamIndex"] as? Number)?.toInt()
        val initialSubtitleStreamIndex = (parameters["initialSubtitleStreamIndex"] as? Number)?.toInt()
        val initialSubtitleDisabled = parameters["initialSubtitleDisabled"] as? Boolean ?: false
        val requestedEngine = parameters["engine"] as? String ?: "automatic"
        val rawHeaders = (parameters["headers"] as? Map<*, *>)
            ?.mapNotNull { (key, value) ->
                val header = key as? String ?: return@mapNotNull null
                val headerValue = value as? String ?: return@mapNotNull null
                header to headerValue
            }
            ?.toMap()
            ?: emptyMap()
        val headers = CoveNetworkPolicy.withUserAgent(rawHeaders)
        val rawMediaHeaders = (parameters["mediaHeaders"] as? Map<*, *>)
            ?.mapNotNull { (key, value) ->
                val header = key as? String ?: return@mapNotNull null
                val headerValue = value as? String ?: return@mapNotNull null
                header to headerValue
            }
            ?.toMap()
            ?: headers
        val mediaHeaders = CoveNetworkPolicy.withUserAgent(rawMediaHeaders)
        val ignoreInvalidCertificates =
            parameters["ignoreInvalidCertificates"] as? Boolean ?: false
        val mediaProxyRoute = CoveMediaProxyRoute.fromMap(parameters["mediaProxyRoute"] as? Map<*, *>)
        val subtitles = (parameters["externalSubtitles"] as? List<*>)
            ?.mapNotNull { value ->
                val subtitle = value as? Map<*, *> ?: return@mapNotNull null
                val subtitleUrl = subtitle["url"] as? String ?: return@mapNotNull null
                ExternalSubtitle(
                    subtitleUrl,
                    subtitle["label"] as? String ?: "外挂字幕",
                    subtitle["codec"] as? String,
                    subtitle["selectedByDefault"] as? Boolean ?: false,
                )
            }
            ?: emptyList()
        val config = Media3PlaybackConfig(
            context = context,
            sessionId = sessionId,
            url = url,
            sourceMimeType = sourceMimeType,
            itemId = itemId,
            title = title,
            subtitle = subtitle,
            artworkUri = artworkUri,
            reportContext = reportContext,
            headers = headers,
            mediaHeaders = mediaHeaders,
            ignoreInvalidCertificates = ignoreInvalidCertificates,
            mediaProxyRoute = mediaProxyRoute,
            subtitles = subtitles,
            subtitlePolicy = subtitlePolicy,
            subtitleDelayMilliseconds = subtitleDelayMilliseconds,
            initialPositionMs = startPositionMs,
            bufferPreset = bufferPreset,
            startupSpeedProfile = startupSpeedProfile,
            startupBufferSeconds = startupBufferSeconds,
            hlsPrefetchEnabled = hlsPrefetchEnabled,
            videoDecoderPreference = videoDecoderPreference,
            audioDecoderPreference = audioDecoderPreference,
            mediaSessionEnabled = mediaSessionEnabled,
            normalizeMovies = normalizeMovies,
            boostDialogue = boostDialogue,
            exoLibassEnabled = exoLibassEnabled,
            videoProcessing = videoProcessing,
            streamingCacheSizeBytes = streamingCacheSizeBytes,
            clearCacheAfterPlayback = clearCacheAfterPlayback,
            bufferTimeLimitSeconds = bufferTimeLimitSeconds,
            bufferByteLimit = bufferByteLimit,
            audioOutputMode = audioOutputMode,
            musicSoundEnabled = musicSoundEnabled,
            isMusic = isMusic,
            musicBandGains = musicBandGains,
            musicBassBoost = musicBassBoost,
            musicSpatialAudio = musicSpatialAudio,
            musicChannelMode = musicChannelMode,
            musicBalance = musicBalance,
            musicPreampDb = musicPreampDb,
            musicSkipSilence = musicSkipSilence,
            initialSpeed = initialSpeed,
            initialResizeMode = initialResizeMode,
            initialSeekMode = initialSeekMode,
            initialAudioStreamIndex = initialAudioStreamIndex,
            initialSubtitleStreamIndex = initialSubtitleStreamIndex,
            initialSubtitleDisabled = initialSubtitleDisabled,
            offlineCacheKey = parameters["offlineCacheKey"] as? String,
            streamingCacheScopeKey = parameters["streamingCacheScopeKey"] as? String,
            offlineOnly = parameters["offlineOnly"] as? Boolean ?: false,
            isLive = isLive,
        )
        return Media3PlatformView(
            config = config,
            media3Player = media3Player,
            subtitleScale = subtitleScale,
            subtitleBold = subtitleBold,
            subtitleBottomPadding = subtitleBottomPadding,
            subtitleTopPadding = subtitleTopPadding,
            subtitleBackgroundColor = subtitleBackgroundColor,
            subtitleBackgroundOpacity = subtitleBackgroundOpacity,
            subtitleColor = subtitleColor,
            subtitleOpacity = subtitleOpacity,
            subtitleOutlineSize = subtitleOutlineSize,
            subtitleShadowOffset = subtitleShadowOffset,
            emitEngineFallback = requestedEngine == "mpv",
        )
    }
}

private fun Map<*, *>.reportableMediaStreams(key: String): List<ReportableMediaStream> =
    (this[key] as? List<*>)?.mapNotNull { value ->
        val stream = value as? Map<*, *> ?: return@mapNotNull null
        val index = (stream["index"] as? Number)?.toInt() ?: return@mapNotNull null
        ReportableMediaStream(
            index = index,
            label = stream["label"] as? String,
            language = stream["language"] as? String,
        )
    } ?: emptyList()

@UnstableApi
internal class Media3PlatformView(
    config: Media3PlaybackConfig,
    private val media3Player: Media3Player,
    subtitleScale: Float,
    subtitleBold: Boolean,
    subtitleBottomPadding: Float,
    subtitleTopPadding: Float,
    subtitleBackgroundColor: Int,
    subtitleBackgroundOpacity: Float,
    subtitleColor: Int,
    subtitleOpacity: Float,
    subtitleOutlineSize: Float,
    subtitleShadowOffset: Float,
    emitEngineFallback: Boolean,
) : PlatformView {
    private val playerView = PlayerView(config.context).apply {
        useController = false
        setKeepContentOnPlayerReset(true)
        subtitleView?.apply {
            applyCoveSubtitleStyle(
                subtitleScale,
                subtitleBold,
                subtitleBottomPadding,
                subtitleTopPadding,
                subtitleBackgroundColor,
                subtitleBackgroundOpacity,
                subtitleColor,
                subtitleOpacity,
                subtitleOutlineSize,
                subtitleShadowOffset,
                coveSubtitleTypeface(
                    config.context,
                    config.subtitlePolicy.fallbackFontAsset,
                    config.subtitlePolicy.customFontPath,
                ),
            )
        }
    }

    init {
        fun start(extensions: Boolean, positionMs: Long) {
            playerView.player = media3Player.prepare(
                config,
                positionMs,
                onExtensionFailure = if (extensions) { position ->
                    android.util.Log.w("CoveMedia3", "extension failure; retry with standard Media3")
                    start(false, position)
                } else null,
            )
            media3Player.attachView(playerView, subtitleScale)
            media3Player.setVideoMirror(config.videoProcessing?.get("mirror") == true)
        }
        try {
            start(true, config.initialPositionMs)
        } catch (error: Throwable) {
            android.util.Log.e("CoveMedia3", "init: " + error.javaClass.name + "\n" + error.stackTrace.take(12).joinToString("\n"))
            if (!isMediaExtensionFailure(error)) throw error
            start(false, config.initialPositionMs)
        }
        if (emitEngineFallback) media3Player.emitEngineFallback(config.sessionId)
    }

    override fun getView() = playerView
    override fun dispose() = media3Player.detachView(playerView)
}

internal fun isMediaExtensionFailure(error: Throwable): Boolean =
    generateSequence(error) { it.cause }.take(8).any { cause ->
        cause is LinkageError || cause.stackTrace.any { frame ->
            val name = frame.className
            name.contains("Media3Libass") || name.contains("DoviExtractor") ||
                name.contains("DoviBridge") || name.contains("CuelessSeek") ||
                name.contains("ZlibMatroska") || name.contains("AssMatroska") ||
                name.contains("AssSubtitle") || name.contains("peerless2012") ||
                name.contains("ffmpeg.Ffmpeg")
        }
    }
