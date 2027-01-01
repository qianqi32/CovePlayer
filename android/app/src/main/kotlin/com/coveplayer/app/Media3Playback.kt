package com.coveplayer.app

import android.app.Activity
import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.app.PictureInPictureParams
import android.content.DialogInterface
import android.content.Intent
import android.content.Context
import android.content.IntentFilter
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Typeface
import android.media.AudioManager
import android.media.audiofx.BassBoost
import android.media.audiofx.Equalizer
import android.media.audiofx.DynamicsProcessing
import android.media.AudioAttributes as PlatformAudioAttributes
import android.media.MediaMetadataRetriever
import android.net.ConnectivityManager
import android.net.Network
import android.net.TrafficStats
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.os.SystemClock
import android.provider.Settings
import android.util.Rational
import android.util.Log
import android.view.PixelCopy
import android.view.SurfaceView
import android.view.TextureView
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.Player
import androidx.media3.common.PlaybackException
import androidx.media3.exoplayer.SeekParameters
import androidx.media3.exoplayer.ScrubbingModeParameters
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSourceException
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.FileDataSource
import androidx.media3.datasource.HttpDataSource
import androidx.media3.datasource.TransferListener
import androidx.media3.datasource.cache.CacheDataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.LoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.ExoPlaybackException
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.mediacodec.MediaCodecDecoderException
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.source.TrackGroupArray
import androidx.media3.exoplayer.trackselection.ExoTrackSelection
import androidx.media3.common.Timeline
import androidx.media3.exoplayer.source.LoadEventInfo
import androidx.media3.exoplayer.source.MediaLoadData
import androidx.media3.exoplayer.source.MergingMediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.exoplayer.source.SingleSampleMediaSource
import androidx.media3.extractor.ExtractorsFactory
import androidx.media3.extractor.text.SubtitleExtractor
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.exoplayer.hls.DefaultHlsExtractorFactory
import androidx.media3.exoplayer.hls.HlsMediaSource
import androidx.media3.ui.AspectRatioFrameLayout
import androidx.media3.ui.PlayerView
import androidx.media3.ui.CaptionStyleCompat
import androidx.mediarouter.app.MediaRouteChooserDialogFragment
import androidx.mediarouter.media.MediaRouter
import androidx.mediarouter.media.MediaRouteSelector
import com.google.android.gms.cast.CastMediaControlIntent
import com.google.android.gms.cast.CastStatusCodes
import com.google.android.gms.cast.MediaInfo
import com.google.android.gms.cast.MediaLoadRequestData
import com.google.android.gms.cast.MediaMetadata
import com.google.android.gms.cast.framework.CastContext
import com.google.android.gms.cast.framework.CastSession
import com.google.android.gms.cast.framework.SessionManagerListener
import com.google.android.gms.common.images.WebImage
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.InterruptedIOException
import java.io.IOException
import java.net.SocketException
import java.security.MessageDigest
import java.net.UnknownHostException
import java.io.ByteArrayOutputStream
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import android.util.LruCache
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@UnstableApi
internal class Media3Player : EventChannel.StreamHandler {
    private var exoPlayer: ExoPlayer? = null
    private var events: EventChannel.EventSink? = null
    private var pictureInPicture = false
    private var playerView: PlayerView? = null
    private var appContext: Context? = null
    private var offlineCache: androidx.media3.datasource.cache.Cache? = null
    private val streamingCache = Media3StreamingCache()
    private val preloadExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private var preloadTask: java.util.concurrent.Future<*>? = null
    private var preloadSessionId: String? = null
    private var preloadAttemptId: Long? = null
    private data class CachedPart(val key: String, val start: Long, val end: Long)
    private data class PreloadedRange(
        val cache: Any, val key: String, val parts: List<CachedPart>, val session: String, val attempt: Long?,
        val headers: Map<String, String>, val insecure: Boolean, val route: CoveMediaProxyRoute,
    )
    private var completedPreload: PreloadedRange? = null
    private var preloadPolicy: NativeSubtitlePlaybackPolicy? = null
    private var pendingSource: NextMediaSource? = null
    private var playingSource: NextMediaSource? = null
    private var preloadCancellation: AtomicBoolean? = null
    private val streamingCacheClearPending = AtomicBoolean(false)
    private var activeStreamingCache = false
    private var streamingCacheMaximumBytes = 0L
    private var clearCacheAfterPlayback = false
    // MediaMetadataRetriever has no CacheDataSource integration. Keep the
    // cache-only state here so thumbnail and frame work cannot reopen the
    // negotiated URL while an offline fallback is playing.
    private var offlineOnly = false
    private var itemId: String? = null
    private var reportContext: PlaybackReportContext? = null
    private var thumbnailUrl: String? = null
    private var thumbnailHeaders: Map<String, String> = emptyMap()
    private var thumbnailSession = 0L
    private val thumbnailExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private val thumbnailCache = LruCache<Int, ByteArray>(12)
    private val thumbnailRequests = mutableMapOf<Int, MutableList<MethodChannel.Result>>()
    private var subtitleConfigurations: List<MediaItem.SubtitleConfiguration> = emptyList()
    private val failedSubtitleUris = mutableSetOf<Uri>()
    private var pendingSidecarSelection: String? = null
    private var pendingSubtitleRestoreId: String? = null
    private var pendingSubtitleWarning: String? = null
    private var subtitleRestoreGeneration = 0L
    private var playbackMediaItem: MediaItem? = null
    private var playbackSourceBuilder: ((MediaItem) -> MediaSource)? = null
    private var libass: Media3Libass? = null
    private val mkvFontExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private var mkvFontCancellation: AtomicBoolean? = null
    private var mkvFontTask: java.util.concurrent.Future<*>? = null
    private val normalization = AudioNormalizationEffect { _, tag, message -> Log.i(tag, message) }
    private var embeddedSubtitleOffsetSource: SubtitleOffsetMediaSource? = null
    private var sidecarSubtitleOffsetSources: List<SubtitleOffsetMediaSource> = emptyList()
    private var manualSubtitleOffsetUs = 0L
    private var hlsSubtitleOffsetUs = 0L
    private var frameExportCancellationListener: (() -> Unit)? = null
    @Volatile private var audioDelayUs = 0L
    @Volatile private var bluetooth = false
    @Volatile private var desiredSpeed = 1f
    private var desiredResizeMode = "fit"
    private var desiredSeekMode = "precise"
    private val retryHandler = Handler(Looper.getMainLooper())
    private val snapshotHandler = Handler(Looper.getMainLooper())
    private var retryAttempts = 0
    private var decoderRetryAttempts = 0
    private var retriedReclaimedDecoder = false
    private var retryTask: Runnable? = null
    private var resumeRecoveryTask: Runnable? = null
    private var networkRetryManager: ConnectivityManager? = null
    private var networkRetryCallback: ConnectivityManager.NetworkCallback? = null
    private var snapshotTask: Runnable? = null
    private var volumeGain: VolumeGainProcessor? = null

    fun setVolumeGain(sessionId: String?, db: Int): Boolean {
        if (sessionId == null || sessionId != activeSession?.id) return false
        val processor = volumeGain ?: return false
        processor.setGain(db)
        return true
    }

    private var activeSession: PlayerSession? = null
    private var sessionGeneration = 0L
    private var dvPath: DvPlaybackPath? = null
    private var outputAudio: String? = null
    private var forcePcm = false
    private var videoDecoderName: String? = null
    private var inputBitrate: Long? = null
    private var videoHardware: Boolean? = null
    private var videoHardwareAvailable: Boolean? = null
    private var audioDecoderName: String? = null
    private var droppedVideoFrames = 0L
    private var subtitleTypeface: Typeface? = null
    private var subtitleFallbackFontAsset = "assets/fonts/HarmonyOS_Sans_SC_Regular.ttf"
    private var mediaSessionEnabled = true
    private var musicEqualizer: Equalizer? = null
    private var musicBassBoost: BassBoost? = null
    private var musicChannelEffect: DynamicsProcessing? = null
    private var musicSoundEnabled = false
    private var musicBandGains = listOf(0, 0, 0, 0, 0)
    private var musicBassStrength = 0
    private var musicSpatialAudio = false
    private var musicChannelMode = "stereo"
    private var musicBalance = 0
    private var musicPreampDb = 0
    private var musicSkipSilence = false
    private var musicIsMusic = false
    private var musicAudioOutputMode = "automatic"
    private var musicSoundUnavailable = false

    fun setMusicSoundPreferences(
        enabled: Boolean,
        bandGains: List<Int>,
        bassBoost: Int,
        spatialAudio: Boolean,
        channelMode: String,
        balance: Int,
        preampDb: Int,
        skipSilence: Boolean,
    ): Boolean {
        require(bandGains.size == 5 && bandGains.all { it in -12..12 })
        require(bassBoost in 0..1000)
        require(channelMode in setOf("stereo", "left", "right"))
        require(balance in -100..100)
        require(preampDb in -12..12)
        musicSoundEnabled = enabled
        musicBandGains = bandGains
        musicBassStrength = bassBoost
        musicSpatialAudio = spatialAudio
        musicChannelMode = channelMode
        musicBalance = balance
        musicPreampDb = preampDb
        musicSkipSilence = skipSilence
        exoPlayer?.let { player ->
            player.skipSilenceEnabled = musicIsMusic && skipSilence
            player.trackSelectionParameters = player.trackSelectionParameters.buildUpon()
                .setMaxAudioChannelCount(
                    if (musicAudioOutputMode == "stereo" ||
                        (musicIsMusic && (channelMode != "stereo" || balance != 0))) 2
                    else Int.MAX_VALUE,
                ).build()
            if (musicIsMusic && Build.VERSION.SDK_INT >= 32) {
                player.setAudioAttributes(
                    AudioAttributes.Builder().setSpatializationBehavior(
                        if (spatialAudio) PlatformAudioAttributes.SPATIALIZATION_BEHAVIOR_AUTO
                        else PlatformAudioAttributes.SPATIALIZATION_BEHAVIOR_NEVER,
                    ).build(),
                    true,
                )
            }
        }
        return applyMusicSoundPreferences()
    }

    private fun releaseMusicSoundEffects() {
        musicEqualizer?.release()
        musicEqualizer = null
        musicBassBoost?.release()
        musicBassBoost = null
        musicChannelEffect?.release()
        musicChannelEffect = null
    }

    private fun applyMusicSoundPreferences(): Boolean {
        releaseMusicSoundEffects()
        musicSoundUnavailable = false
        val sessionId = exoPlayer?.audioSessionId ?: return true
        if (!musicIsMusic) return true
        if (musicSpatialAudio && Build.VERSION.SDK_INT < 32) {
            musicSoundUnavailable = true
            emitCurrent(mapOf("type" to "musicSoundError"))
            return false
        }
        if ((musicChannelMode != "stereo" || musicBalance != 0 || musicPreampDb != 0) &&
            Build.VERSION.SDK_INT < 28) {
            musicSoundUnavailable = true
            emitCurrent(mapOf("type" to "musicSoundError"))
            return false
        }
        if (sessionId == C.AUDIO_SESSION_ID_UNSET) return true
        try {
            if (musicSoundEnabled) {
                val equalizer = Equalizer(0, sessionId)
                musicEqualizer = equalizer
                val frequencies = intArrayOf(60, 230, 910, 3600, 14000)
                val range = equalizer.bandLevelRange
                for (index in frequencies.indices) {
                    val band = equalizer.getBand(frequencies[index] * 1000)
                    val level = (musicBandGains[index] * 100)
                        .coerceIn(range[0].toInt(), range[1].toInt()).toShort()
                    equalizer.setBandLevel(band, level)
                }
                equalizer.enabled = true
                if (musicBassStrength > 0) {
                    val bass = BassBoost(0, sessionId)
                    musicBassBoost = bass
                    bass.setStrength(musicBassStrength.toShort())
                    bass.enabled = true
                }
            }
            if (musicChannelMode != "stereo" || musicBalance != 0 || musicPreampDb != 0) {
                val channelEffect = DynamicsProcessing(sessionId)
                musicChannelEffect = channelEffect
                if (channelEffect.channelCount < 2) {
                    throw IllegalStateException("Stereo channel effect unavailable")
                }
                val leftGain = if (musicChannelMode == "right") -60f
                    else musicPreampDb - if (musicBalance > 0) 60f * musicBalance / 100 else 0f
                val rightGain = if (musicChannelMode == "left") -60f
                    else musicPreampDb - if (musicBalance < 0) -60f * musicBalance / 100 else 0f
                channelEffect.setInputGainbyChannel(0, leftGain)
                channelEffect.setInputGainbyChannel(1, rightGain)
                channelEffect.enabled = true
            }
            return true
        } catch (error: RuntimeException) {
            releaseMusicSoundEffects()
            musicSoundUnavailable = true
            Log.w(TAG, "Music sound effect unavailable for current audio session", error)
            emitCurrent(mapOf("type" to "musicSoundError"))
            return false
        }
    }

    fun setOfflineCache(cache: androidx.media3.datasource.cache.Cache) {
        offlineCache = cache
    }

    fun clearStreamingCache(context: Context, result: MethodChannel.Result) {
        if (exoPlayer != null || !streamingCacheClearPending.compareAndSet(false, true)) {
            result.error("cache_clear_busy", "请先关闭播放器或等待当前清理完成", null)
            return
        }
        streamingCache.invalidateSources()
        cancelPreload()
        scheduleStreamingCacheClear(context.applicationContext) { error ->
            if (error == null) result.success(null)
            else result.error("cache_clear_failed", "清空磁盘缓存失败", null)
        }
    }

    private fun scheduleStreamingCacheClear(context: Context, completed: (Exception?) -> Unit) {
        // 清理与预读共用队列；若取消后的网络读取迟迟不退出，及时报告失败。
        val state = AtomicInteger(0)
        val timeout = Runnable {
            if (state.compareAndSet(0, 2)) {
                streamingCacheClearPending.set(false)
                completed(IOException("Waiting for preload cancellation timed out"))
            }
        }
        retryHandler.postDelayed(timeout, 30_000L)
        try {
            preloadExecutor.execute {
                if (!state.compareAndSet(0, 1)) return@execute
                val error = try {
                    streamingCache.clear(context)
                    null
                } catch (failure: Exception) {
                    failure
                } finally {
                    streamingCacheClearPending.set(false)
                }
                retryHandler.post {
                    retryHandler.removeCallbacks(timeout)
                    completed(error)
                }
            }
        } catch (error: Exception) {
            retryHandler.removeCallbacks(timeout)
            if (state.compareAndSet(0, 2)) {
                streamingCacheClearPending.set(false)
                completed(error)
            }
        }
    }

    private fun invalidatePreload() {
        pendingSource?.release()
        pendingSource = null
    }

    fun cancelPreload(expectedSessionId: String? = null, expectedAttemptId: Long? = null) {
        completedPreload?.let {
            if ((expectedSessionId == null || it.session == expectedSessionId) &&
                (expectedAttemptId == null || it.attempt == expectedAttemptId)) completedPreload = null
        }
        pendingSource?.let { pending ->
            if ((expectedSessionId == null || pending.session == expectedSessionId) &&
                (expectedAttemptId == null || pending.attempt == expectedAttemptId)
            ) {
                invalidatePreload()
                completedPreload = null
            }
        }
        val cancellation = preloadCancellation ?: return
        if (expectedSessionId != null && expectedSessionId != preloadSessionId) return
        if (expectedAttemptId != null && expectedAttemptId != preloadAttemptId) return
        val canceledAttemptId = preloadAttemptId
        cancellation.set(true)
        preloadTask?.cancel(true)
        preloadTask = null
        preloadCancellation = null
        preloadSessionId = null
        preloadAttemptId = null
        emitCurrent(mapOf("type" to "preload", "status" to "cancel_requested", "attemptId" to canceledAttemptId))
    }

    fun detailHead(context: Context, scope: String, url: String, limit: Long, offset: Long, bytes: ByteArray?): Boolean {
        check(!streamingCacheClearPending.get())
        require(scope.isNotBlank() && limit in 1..(2L shl 30))
        return streamingCache.detailHead(context, limit, streamingCacheKey(scope, url), offset, bytes)
    }

    private fun streamingCacheKey(scope: String, url: String): String {
        // 该缓存键不包含可能含凭据的原始 URL，且同一输入跨进程保持稳定。
        val source = "${scope.length}:$scope${stableStreamUrl(url)}"
        return java.util.UUID.nameUUIDFromBytes(source.toByteArray(Charsets.UTF_8)).toString()
    }

    /** 预读下一集的文件头或起播位置对应的点播分片。 */
    fun preload(
        context: Context,
        url: String,
        sourceMimeType: String?,
        headers: Map<String, String>,
        cacheScopeKey: String,
        maximumBytes: Long,
        startPositionMs: Long,
        ignoreInvalidCertificates: Boolean,
        mediaProxyRoute: CoveMediaProxyRoute,
        sessionId: String? = null,
        attemptId: Long? = null,
    ): String {
        if (sessionId == null || sessionId != activeSession?.id) return "session_changed"
        if (streamingCacheClearPending.get() || !activeStreamingCache) return "cache_unavailable"
        if (clearCacheAfterPlayback) return "cache_cleared_after_playback"
        val cache = streamingCache.current() ?: return "cache_unavailable"
        val hls = isHlsSource(url, sourceMimeType)
        val adaptive = hls || isDashSource(url, sourceMimeType)
        val cacheKey = streamingCacheKey(cacheScopeKey, url)
        val length = maximumBytes.coerceIn(0L, 128L * 1024 * 1024)
        if (length == 0L) return "invalid_length"
        cancelPreload()
        val cancellation = AtomicBoolean(false)
        val upstream = PrimaryMediaHeadersDataSourceFactory(
            primaryUrl = url,
            headers = CoveNetworkPolicy.withUserAgent(headers),
            ignoreInvalidCertificates = ignoreInvalidCertificates,
            mediaProxyRoute = mediaProxyRoute,
            http2Enabled = CoveMediaHttp2.enabled(context),
        )
        preloadCancellation = cancellation
        preloadSessionId = sessionId
        preloadAttemptId = attemptId
        preloadTask = preloadExecutor.submit {
            try {
                retryHandler.post {
                    if (preloadCancellation === cancellation && !cancellation.get() &&
                        activeSession?.id == sessionId && preloadAttemptId == attemptId
                    ) {
                        emitCurrent(mapOf("type" to "preload", "status" to "in_progress", "attemptId" to attemptId))
                    }
                }
                val parts = if (adaptive) {
                    val indexCache = CacheDataSource.Factory().setCache(cache)
                        .setCacheKeyFactory { streamingCacheKey(cacheKey, it.uri.toString()) }
                    val cacheOnly = streamingCache.track(indexCache) { streamingCacheClearPending.get() }
                    AdaptivePreload(upstream, cacheOnly, cancellation, startPositionMs * 1000)
                        .segments(Uri.parse(url), hls)
                } else listOf({ DataSpec(Uri.parse(url)) })
                val ranges = mutableListOf<CachedPart>()
                val buffer = ByteArray(64 * 1024)
                var read = 0L
                var cachedBytes = 0L
                for ((index, resolvePart) in parts.withIndex()) {
                    if (cancellation.get()) return@submit
                    val part = resolvePart()
                    val key = if (adaptive) streamingCacheKey(cacheKey, part.uri.toString()) else cacheKey
                    val share = (length - read) / (parts.size - index)
                    if (share == 0L) break
                    val limit = minOf(share, part.length.takeIf { it > 0 } ?: share)
                    val spec = part.buildUpon().setLength(limit).setKey(key).build()
                    var count = 0L
                    val factory = CacheDataSource.Factory().setCache(cache)
                        .setUpstreamDataSourceFactory(upstream).setCacheKeyFactory { key }
                    val dataSource = streamingCache.track(factory, onClosed = {
                        if (!cancellation.get() && count > 0) {
                            cachedBytes += cache.getCachedBytes(key, spec.position, count)
                            ranges.add(CachedPart(key, spec.position, spec.position + count))
                        }
                    }) { streamingCacheClearPending.get() }.createDataSource()
                    try {
                        dataSource.open(spec)
                        while (count < limit && !cancellation.get()) {
                            val n = dataSource.read(buffer, 0, minOf(buffer.size.toLong(), limit - count).toInt())
                            if (n == C.RESULT_END_OF_INPUT) break
                            count += n
                        }
                    } finally {
                        dataSource.close()
                    }
                    if (count == 0L) throw IOException("Empty media range")
                    read += count
                }
                if (cancellation.get()) return@submit
                val completed = read > 0 && cachedBytes == read
                retryHandler.post {
                    if (preloadCancellation !== cancellation || cancellation.get() ||
                        activeSession?.id != sessionId) return@post
                    preloadTask = null
                    preloadCancellation = null
                    preloadSessionId = null
                    preloadAttemptId = null
                    if (completed) {
                        completedPreload = PreloadedRange(cache, cacheKey, ranges, sessionId, attemptId,
                            CoveNetworkPolicy.withUserAgent(headers), ignoreInvalidCertificates, mediaProxyRoute)
                        val policy = preloadPolicy
                        if (policy != null) {
                            runCatching {
                                val factory = CacheDataSource.Factory().setCache(cache)
                                    .setUpstreamDataSourceFactory(upstream)
                                    .setFlags(CacheDataSource.FLAG_IGNORE_CACHE_ON_ERROR)
                                    .setCacheKeyFactory { spec ->
                                        if (adaptive) streamingCacheKey(cacheKey, spec.uri.toString()) else cacheKey
                                    }
                                val data = streamingCache.track(factory) { streamingCacheClearPending.get() }
                                val next = NextMediaSource(
                                    context.applicationContext, sessionId, attemptId, url, startPositionMs,
                                    policy, libass != null, sourceMimeType, CoveNetworkPolicy.withUserAgent(headers),
                                    ignoreInvalidCertificates, mediaProxyRoute,
                                    DvPlaybackPath(context).apply {
                                        allowConversion = !adaptive && sourceMimeType != MimeTypes.VIDEO_MP2T
                                    },
                                )
                                pendingSource = next
                                next.prepare(data, hls, upstream)
                            }.onFailure { invalidatePreload() }
                        }
                    }
                    emitCurrent(
                        mapOf(
                            "type" to "preload",
                            "attemptId" to attemptId,
                            "status" to if (completed) "completed" else "failed",
                            "bytes" to cachedBytes,
                            "reason" to if (completed) null else "cache_incomplete",
                        ),
                    )
                }
            } catch (error: Exception) {
                if (!cancellation.get()) {
                    val responseCode = findHttpResponseCode(error)
                    val reason = when (responseCode) {
                        401 -> "authentication"
                        403 -> "forbidden"
                        404, 410 -> "stream_expired"
                        429 -> "server_busy"
                        in 500..599 -> "server_unavailable"
                        else -> when {
                            error is AdaptivePreload.Unsupported -> "unsupported_stream"
                            hasNetworkCause(error) -> "network"
                            error is IOException -> "preload_io_error"
                            else -> "preload_failed"
                        }
                    }
                    retryHandler.post {
                        if (preloadCancellation !== cancellation || cancellation.get() ||
                            activeSession?.id != sessionId) return@post
                        preloadTask = null
                        preloadCancellation = null
                        preloadSessionId = null
                        preloadAttemptId = null
                        emitCurrent(
                            mapOf(
                                "type" to "preload",
                                "attemptId" to attemptId,
                                "status" to if (error is AdaptivePreload.Unsupported) "skipped" else "failed",
                                "reason" to reason,
                                "responseCode" to responseCode,
                            ),
                        )
                    }
                }
            }
        }
        return "started"
    }

    private fun observePreloadedRange(range: PreloadedRange, session: PlayerSession): DataSource.Factory {
        val positions = java.util.IdentityHashMap<DataSource, Long>()
        val reported = AtomicBoolean(false)
        val listener = object : TransferListener {
            override fun onTransferInitializing(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) = Unit

            override fun onTransferStart(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) {
                if (!isNetwork && range.parts.any { it.key == dataSpec.key }) {
                    synchronized(positions) {
                        positions[source] = dataSpec.uriPositionOffset + dataSpec.position
                    }
                }
            }

            override fun onBytesTransferred(
                source: DataSource,
                dataSpec: DataSpec,
                isNetwork: Boolean,
                bytesTransferred: Int,
            ) {
                val start = synchronized(positions) {
                    val position = positions[source] ?: return
                    positions[source] = position + bytesTransferred
                    position
                }
                if (bytesTransferred > 0 && range.parts.any {
                        it.key == dataSpec.key && start < it.end && start + bytesTransferred > it.start
                    } && reported.compareAndSet(false, true)
                ) {
                    retryHandler.post {
                        if (activeSession == session) {
                            emitCurrent(mapOf("type" to "preload_range_reused"))
                        }
                    }
                }
            }

            override fun onTransferEnd(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) {
                synchronized(positions) { positions.remove(source) }
            }
        }
        return FileDataSource.Factory().setListener(listener)
    }

    fun setFrameExportCancellationListener(listener: (() -> Unit)?) {
        frameExportCancellationListener = listener
    }

    fun prepare(
        context: Context,
        sessionId: String,
        url: String,
        itemId: String,
        title: String,
        subtitle: String?,
        artworkUri: String?,
        reportContext: PlaybackReportContext?,
        headers: Map<String, String>,
        mediaHeaders: Map<String, String>,
        ignoreInvalidCertificates: Boolean,
        mediaProxyRoute: CoveMediaProxyRoute,
        subtitles: List<ExternalSubtitle>,
        subtitlePolicy: NativeSubtitlePlaybackPolicy,
        startPositionMs: Long,
        bufferPreset: String,
        startupSpeedProfile: String,
        startupBufferSeconds: Int,
        hlsPrefetchEnabled: Boolean,
        videoDecoderPreference: String,
        audioDecoderPreference: String,
        mediaSessionEnabled: Boolean,
        normalizeMovies: Boolean,
        boostDialogue: Boolean,
        exoLibassEnabled: Boolean,
        streamingCacheSizeBytes: Long,
        clearCacheAfterPlayback: Boolean,
        bufferTimeLimitSeconds: Int,
        bufferByteLimit: Int,
        audioOutputMode: String,
        musicSoundEnabled: Boolean,
        isMusic: Boolean,
        musicBandGains: List<Int>,
        musicBassBoost: Int,
        musicSpatialAudio: Boolean,
        musicChannelMode: String,
        musicBalance: Int,
        musicPreampDb: Int,
        musicSkipSilence: Boolean,
        subtitleDelayMilliseconds: Long,
        offlineCacheKey: String?,
        streamingCacheScopeKey: String?,
        offlineOnly: Boolean,
        initialSpeed: Double,
        initialResizeMode: String,
        initialSeekMode: String,
        initialAudioStreamIndex: Int?,
        initialSubtitleStreamIndex: Int?,
        initialSubtitleDisabled: Boolean,
        isLive: Boolean = false,
        sourceMimeType: String? = null,
        videoProcessing: Map<*, *>? = null,
        onExtensionFailure: ((Long) -> Unit)? = null,
    ): ExoPlayer {
        val previousPreload = completedPreload
        completedPreload = null
        val candidate = pendingSource
        val previousSession = activeSession?.id ?: previousPreload?.session
        pendingSource = null
        release()
        val hlsSource = isHlsSource(url, sourceMimeType)
        val dashSource = isDashSource(url, sourceMimeType)
        val adaptiveSource = hlsSource || dashSource
        val remoteTs = sourceMimeType == MimeTypes.VIDEO_MP2T && !adaptiveSource &&
            !isLive && !offlineOnly && offlineCacheKey == null
        val tsCompatibility = remoteTs && onExtensionFailure == null
        Log.i(
            TAG,
            "prepare session=$sessionId item=$itemId url=${diagnosticUri(Uri.parse(url))} " +
                "startPositionMs=$startPositionMs offlineOnly=$offlineOnly headers=${mediaHeaders.keys.joinToString(",")}",
        )
        val session = PlayerSession(sessionId, ++sessionGeneration)
        this.itemId = itemId
        this.offlineOnly = offlineOnly
        this.reportContext = reportContext
        this.mediaSessionEnabled = mediaSessionEnabled
        this.musicIsMusic = isMusic
        this.musicAudioOutputMode = audioOutputMode
        this.streamingCacheMaximumBytes = streamingCacheSizeBytes.coerceAtLeast(0L)
        this.clearCacheAfterPlayback = clearCacheAfterPlayback
        subtitleTypeface = coveSubtitleTypeface(
            context,
            subtitlePolicy.fallbackFontAsset,
            subtitlePolicy.customFontPath,
        )
        subtitleFallbackFontAsset = subtitlePolicy.fallbackFontAsset
        desiredSpeed = initialSpeed.toFloat().coerceIn(0.25f, 8.0f)
        desiredResizeMode = initialResizeMode
        desiredSeekMode = initialSeekMode
        manualSubtitleOffsetUs = subtitleDelayMilliseconds.coerceIn(-10_000L, 10_000L) * 1000L
        hlsSubtitleOffsetUs = 0L
        thumbnailUrl = url
        thumbnailHeaders = CoveNetworkPolicy.withUserAgent(headers)
        failedSubtitleUris.clear()
        pendingSidecarSelection = null
        pendingSubtitleRestoreId = null
        pendingSubtitleWarning = null
        subtitleConfigurations = subtitles.mapIndexed { index, subtitle ->
            MediaItem.SubtitleConfiguration.Builder(android.net.Uri.parse(subtitle.url))
                .setId("sidecar-$index")
                .setLabel(subtitle.label)
                .setMimeType(
                    subtitle.codec?.let(::subtitleMimeType)
                        ?: subtitleMimeTypeForUrl(subtitle.url),
                )
                .setSelectionFlags(
                    if (subtitle.selectedByDefault) C.SELECTION_FLAG_DEFAULT else 0,
                )
                .build()
        }
        retryAttempts = 0
        decoderRetryAttempts = 0
        retriedReclaimedDecoder = false
        initialTrackSelections.clear()
        dvPath = null
        outputAudio = null
        forcePcm = false
        videoDecoderName = null
        inputBitrate = null
        videoHardware = null
        videoHardwareAvailable = null
        audioDecoderName = null
        droppedVideoFrames = 0L
        appContext = context.applicationContext
        val startupResponses = AtomicInteger(0)
        val upstreamFactory = DefaultDataSource.Factory(
            context,
            PrimaryMediaHeadersDataSourceFactory(
                primaryUrl = url,
                headers = mediaHeaders,
                ignoreInvalidCertificates = ignoreInvalidCertificates,
                mediaProxyRoute = mediaProxyRoute,
                http2Enabled = CoveMediaHttp2.enabled(context),
                requestInitialRange = !isLive && !offlineOnly && !adaptiveSource && !remoteTs &&
                    reportContext?.playMethod == "DirectStream",
                onPrimaryResponse = { response ->
                    if (startupResponses.getAndIncrement() < 4) {
                        retryHandler.post {
                            if (activeSession == session) emitCurrent(response)
                        }
                    }
                },
            ),
        )
        val onlineCache = if (
            offlineCacheKey == null && !isLive && !tsCompatibility && !streamingCacheClearPending.get()
        ) {
            streamingCache.get(context, streamingCacheMaximumBytes)
        } else {
            null
        }
        activeStreamingCache = onlineCache != null
        val preloadedRange = previousPreload?.takeIf {
            onlineCache != null && it.cache === onlineCache &&
                !streamingCacheScopeKey.isNullOrBlank() && it.headers == CoveNetworkPolicy.withUserAgent(mediaHeaders) &&
                it.insecure == ignoreInvalidCertificates && it.route.sameConfiguration(mediaProxyRoute) &&
                it.key == streamingCacheKey(streamingCacheScopeKey, url)
        }
        val dataSourceFactory = if (offlineCacheKey != null && offlineCache != null) {
            CacheDataSource.Factory()
                .setCache(offlineCache!!)
                // A completed offline download must never fall through to the
                // network. The cache-only upstream turns a miss into a playback
                // error, while the online path remains cache-first with HTTP
                // as its explicit upstream.
                .setUpstreamDataSourceFactory(
                    if (offlineOnly) OfflineCacheOnlyDataSourceFactory() else upstreamFactory,
                )
                .apply {
                    setFlags(CacheDataSource.FLAG_IGNORE_CACHE_ON_ERROR)
                }
                .setCacheKeyFactory { offlineCacheKey }
        } else if (onlineCache != null) {
            val factory = CacheDataSource.Factory()
                .setCache(onlineCache)
                .setUpstreamDataSourceFactory(upstreamFactory)
                .setFlags(CacheDataSource.FLAG_IGNORE_CACHE_ON_ERROR)
                .apply {
                    if (preloadedRange != null) {
                        setCacheReadDataSourceFactory(observePreloadedRange(preloadedRange, session))
                    } else if (!adaptiveSource && !streamingCacheScopeKey.isNullOrBlank()) {
                        val key = streamingCacheKey(streamingCacheScopeKey, url)
                        val head = streamingCache.takeHead(key)
                        if (head != null) {
                            val range = PreloadedRange(onlineCache, key, listOf(CachedPart(key, 0L, head)),
                                session.id, null, mediaHeaders, ignoreInvalidCertificates, mediaProxyRoute)
                            setCacheReadDataSourceFactory(observePreloadedRange(range, session))
                        }
                    }
                    if (adaptiveSource && !streamingCacheScopeKey.isNullOrBlank()) {
                        val parent = streamingCacheKey(streamingCacheScopeKey, url)
                        setCacheKeyFactory { streamingCacheKey(parent, it.uri.toString()) }
                    } else if (!streamingCacheScopeKey.isNullOrBlank()) {
                        setCacheKeyFactory { dataSpec ->
                            if (dataSpec.uri.toString() == url) {
                                streamingCacheKey(streamingCacheScopeKey, url)
                            } else {
                                dataSpec.key ?: dataSpec.uri.toString()
                            }
                        }
                    }
                }
            streamingCache.track(factory) { streamingCacheClearPending.get() }
        } else {
            upstreamFactory
        }
        val subtitleDataSourceFactory = SubtitleSizeLimitDataSourceFactory(
            dataSourceFactory,
            subtitlePolicy.maximumSubtitleBytes,
        )
        // 预载只保留显示能力的判断结果，播放接管时重新核对外接屏与当前显示模式。
        val currentPath = DvPlaybackPath(context).apply {
            allowConversion = !adaptiveSource && sourceMimeType != MimeTypes.VIDEO_MP2T && !isLive
        }
        val mismatch = when {
            candidate == null -> null
            preloadedRange == null -> "cache_key_changed"
            candidate.session != previousSession || candidate.session != preloadedRange.session ||
                candidate.attempt != preloadedRange.attempt -> "session_changed"
            onExtensionFailure == null -> "extension_fallback"
            candidate.dvPath.allowConversion != currentPath.allowConversion ||
                currentPath.allowConversion && candidate.dvPath.mode != currentPath.mode -> "video_policy_changed"
            clearCacheAfterPlayback -> "cache_cleared_after_playback"
            else -> candidate.mismatch(url, startPositionMs, subtitlePolicy, exoLibassEnabled, sourceMimeType, mediaHeaders, ignoreInvalidCertificates, mediaProxyRoute)
        }
        val preparedSource = if (mismatch == null) {
            runCatching { candidate?.take { onHlsSubtitleOffset(session.generation, it) } }.getOrNull()
        } else null
        if (preparedSource == null) candidate?.release() else playingSource = candidate
        val takeover = when {
            preparedSource != null -> "source_taken"
            previousPreload != null -> mismatch ?: "source_unavailable"
            else -> null
        }
        preloadPolicy = if (onExtensionFailure != null) subtitlePolicy else null
        val ass = playingSource?.transferAss() ?: if (exoLibassEnabled) Media3Libass(context, subtitlePolicy) else null
        libass = ass
        val subtitleParserFactory = ass?.subtitleParserFactory ?: CoveSubtitleParserFactory
        val path = playingSource?.dvPath ?: currentPath
        path.preferSoftware = videoDecoderPreference == "preferSoftware"
        if (path.allowConversion && !isMusic) {
            path.hdrMode = (videoProcessing?.get("hdrMode") as? String)
                ?.takeIf { it in setOf("hdr10Plus", "hdr10", "hlg", "all") } ?: "original"
        }
        if (videoProcessing?.get("interpolate") == true && !isMusic && onExtensionFailure != null) {
            val blocked = when {
                videoDecoderPreference == "hardwareOnly" -> "hardware only"
                isLive -> "live"
                adaptiveSource || remoteTs -> "stream type"
                else -> null
            }
            path.interpolation = FrameInterpolation(context, blocked).apply {
                normalSpeed = desiredSpeed == 1f
                pip = pictureInPicture
            }
        }
        if (onExtensionFailure != null) dvPath = path
        val extractors = when {
            tsCompatibility -> compatibleTsExtractors(subtitleParserFactory)
            onExtensionFailure != null -> playbackExtractors(path, subtitleParserFactory, ass)
            else -> streamingExtractors()
        }
        val mediaSourceFactory = DefaultMediaSourceFactory(subtitleDataSourceFactory, extractors)
            .setSubtitleParserFactory(subtitleParserFactory)
        val excludedDecoders = ConcurrentHashMap.newKeySet<String>()
        val defaultRenderers = if (onExtensionFailure == null)
            DefaultRenderersFactory(context)
                .setEnableDecoderFallback(videoDecoderPreference != "hardwareOnly")
                .experimentalSetEnableMediaCodecVideoRendererPrewarming(true)
                .setMediaCodecSelector(playbackCodecSelector(
                    videoDecoderPreference, audioDecoderPreference, excludedDecoders, extensions = false,
                ))
        else renderersFactory(
            context, path,
            videoDecoderPreference,
            audioDecoderPreference,
            excludedDecoders,
            boostDialogue && !isMusic,
            normalizeMovies && !isMusic,
        )
        val tv = context.resources.configuration.uiMode and android.content.res.Configuration.UI_MODE_TYPE_MASK ==
            android.content.res.Configuration.UI_MODE_TYPE_TELEVISION
        val player = ExoPlayer.Builder(context)
            .apply {
                if (tv && !isMusic && !boostDialogue && !normalizeMovies && !needsPcm() &&
                    path.interpolation?.available != true && path.hdrMode == "original" &&
                    videoDecoderPreference != "preferSoftware" && audioDecoderPreference != "preferSoftware") {
                    val selector = androidx.media3.exoplayer.trackselection.DefaultTrackSelector(context)
                    selector.setParameters(selector.buildUponParameters().setTunnelingEnabled(true))
                    setTrackSelector(selector)
                }
            }
            .apply { playingSource?.let { setPlaybackLooperProvider(it.loopers) } }
            .setRenderersFactory(ass?.renderersFactory(defaultRenderers) ?: defaultRenderers)
            .setLoadControl(
                loadControlFor(
                    context, url, offlineOnly, startupSpeedProfile,
                    bufferPreset,
                    startupBufferSeconds,
                    hlsPrefetchEnabled && !offlineOnly && hlsSource,
                    bufferTimeLimitSeconds,
                    bufferByteLimit,
                ),
            )
            .setMediaSourceFactory(mediaSourceFactory)
            .setHandleAudioBecomingNoisy(true)
            .build()
        exoPlayer = player
        activeSession = session
        ass?.init(player)
        ass?.setOffsets(manualSubtitleOffsetUs, hlsSubtitleOffsetUs)
        player.setAudioAttributes(AudioAttributes.DEFAULT, true)
        setMusicSoundPreferences(
            musicSoundEnabled,
            musicBandGains,
            musicBassBoost,
            musicSpatialAudio,
            musicChannelMode,
            musicBalance,
            musicPreampDb,
            musicSkipSilence,
        )
        player.trackSelectionParameters = player.trackSelectionParameters
            .buildUpon()
            .setMaxAudioChannelCount(
                if ((audioOutputMode == "stereo" && !boostDialogue) ||
                    (isMusic && (musicChannelMode != "stereo" || musicBalance != 0))) 2
                else Int.MAX_VALUE,
            )
            .build()
        setSpeed(desiredSpeed.toDouble())
        setSeekMode(desiredSeekMode)
        val normalize = normalizeMovies && !isMusic
        if (normalize) normalization.attach(player.audioSessionId, 2)
        player.addListener(object : Player.Listener {
            private var retryPreparedSource = preparedSource != null
            private var renderedVideo = false
            private var firstFrameAtMs: Long? = null
            private var runtimeRetryUsed = false
            private var rejectedProfile5 = false

            override fun onAudioSessionIdChanged(audioSessionId: Int) {
                if (!isCurrentSession(player, session)) return
                applyMusicSoundPreferences()
                if (normalize) normalization.attach(audioSessionId, if (boostDialogue) 2 else player.audioFormat?.channelCount)
            }
            override fun onRenderedFirstFrame() {
                startupResponses.set(4)
                if (!isCurrentSession(player, session)) return
                if (!renderedVideo && ass != null && isRemoteMkv(url, sourceMimeType) && !offlineOnly) {
                    val cancellation = AtomicBoolean(false)
                    mkvFontCancellation = cancellation
                    mkvFontTask = Media3MkvFonts.schedule(
                        mkvFontExecutor,
                        url,
                        CoveNetworkPolicy.withUserAgent(mediaHeaders),
                        cancellation,
                        primaryMediaClient(url, mediaHeaders, ignoreInvalidCertificates,
                            mediaProxyRoute, CoveMediaHttp2.enabled(context)),
                        { name, bytes -> retryHandler.post {
                            if (!cancellation.get() && libass === ass) ass.addExtractedFont(name, bytes)
                        } },
                    )
                }
                renderedVideo = true
                if (firstFrameAtMs == null) firstFrameAtMs = SystemClock.elapsedRealtime()
                Log.i(TAG, "first_frame session=${session.id} positionMs=${player.currentPosition}")
                emit(
                    player,
                    session,
                    mapOf(
                        "type" to "firstFrame",
                        "preloadTakeover" to takeover,
                        "elapsedMs" to (SystemClock.elapsedRealtime() - session.startedAtElapsedMs)
                            .coerceAtLeast(0L),
                    ),
                )
            }

            override fun onPlaybackStateChanged(playbackState: Int) {
                if (!isCurrentSession(player, session)) return
                Log.i(
                    TAG,
                    "state session=${session.id} state=${playbackStateName(playbackState)} " +
                        "positionMs=${player.currentPosition} bufferedMs=${player.bufferedPosition}",
                )
                emitState(player, session, playbackState)
                if (playbackState == Player.STATE_READY) {
                    retryAttempts = 0
                    finishSubtitleRecovery(player, session)
                    emitPlaybackInfo(player, session)
                    emitTracks(player, session, player.currentTracks)
                }
            }

            override fun onTimelineChanged(timeline: androidx.media3.common.Timeline, reason: Int) {
                if (!isCurrentSession(player, session)) return
                path.interpolation?.live = isLive || player.isCurrentMediaItemLive
            }

            override fun onPlaybackParametersChanged(playbackParameters: PlaybackParameters) {
                if (!isCurrentSession(player, session)) return
                path.interpolation?.normalSpeed = playbackParameters.speed == 1f
            }

            override fun onIsPlayingChanged(isPlaying: Boolean) {
                if (!isCurrentSession(player, session)) return
                emit(player, session, mapOf("type" to "playing", "value" to isPlaying))
            }

            override fun onTracksChanged(tracks: Tracks) {
                if (!isCurrentSession(player, session)) return
                val profile5 = tracks.groups.any { group ->
                    group.type == C.TRACK_TYPE_VIDEO && (0 until group.length).any { index ->
                        group.isTrackSelected(index) && group.getTrackFormat(index).codecs
                            ?.lowercase(Locale.ROOT)?.let { it.startsWith("dvhe.05") || it.startsWith("dvh1.05") } == true &&
                            group.getTrackFormat(index).let { format ->
                                format.drmInitData == null && !DoviBridge.supportsStream(5,
                                    format.codecs?.split('.')?.getOrNull(2)?.toIntOrNull(),
                                    format.width, format.height, format.frameRate)
                            }
                    }
                }
                if (profile5 && !rejectedProfile5 && !offlineOnly) {
                    rejectedProfile5 = true
                    player.pause()
                    emit(player, session, mapOf("type" to "error", "category" to "decoder", "stage" to "decoder",
                        "dvProfile" to 5, "message" to "当前设备无法原生解码 Dolby Vision P5，请使用 MPV 软件重映射"))
                    return
                }
                ass?.updateTracks(tracks)
                for (group in tracks.groups) {
                    if (group.type != C.TRACK_TYPE_TEXT || !group.isSelected) continue
                    for (index in 0 until group.length) {
                        if (!group.isTrackSelected(index)) continue
                        val format = group.getTrackFormat(index)
                        val sidecar = format.id?.substringAfter(':')?.startsWith("sidecar-") == true
                        Log.i(TAG, "subtitle_selected sidecar=$sidecar mime=${format.sampleMimeType} method=${reportContext?.playMethod}")
                    }
                }
                applyPendingSubtitleRestore(player, tracks)
                pendingSidecarSelection?.let { id ->
                    val group = tracks.groups.firstOrNull { group ->
                        group.type == C.TRACK_TYPE_TEXT && group.length == 1 &&
                            group.getTrackFormat(0).id?.substringAfter(':') == id
                    }
                    if (group != null) {
                        pendingSidecarSelection = null
                        initialTrackSelections += C.TRACK_TYPE_TEXT
                        player.trackSelectionParameters = player.trackSelectionParameters.buildUpon()
                            .addOverride(TrackSelectionOverride(group.mediaTrackGroup, 0))
                            .build()
                    }
                }
                applyInitialTrackSelection(
                    player,
                    C.TRACK_TYPE_AUDIO,
                    initialAudioStreamIndex,
                    reportContext?.audioStreams,
                )
                applyInitialTrackSelection(
                    player,
                    C.TRACK_TYPE_TEXT,
                    initialSubtitleStreamIndex,
                    reportContext?.subtitleStreams,
                    initiallyDisabled = initialSubtitleDisabled,
                )
                emitTracks(player, session, tracks)
            }

            override fun onPlayerError(error: PlaybackException) {
                if (!isCurrentSession(player, session)) return
                if (!needsPcm() && onExtensionFailure != null &&
                    (error.errorCode == PlaybackException.ERROR_CODE_AUDIO_TRACK_INIT_FAILED ||
                        error.errorCode == PlaybackException.ERROR_CODE_AUDIO_TRACK_WRITE_FAILED) &&
                    player.audioFormat?.sampleMimeType in setOf("audio/ac3", "audio/eac3", "audio/eac3-joc",
                        "audio/true-hd", "audio/vnd.dts", "audio/vnd.dts.hd")) {
                    forcePcm = true
                    outputAudio = null
                    reselectAudio()
                    scheduleRetry(player, session)
                    return
                }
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
                    if (!rejectedProfile5) {
                        rejectedProfile5 = true
                        emit(player, session, mapOf("type" to "error", "category" to "decoder",
                            "stage" to "decoder", "dvProfile" to 5,
                            "message" to "Dolby Vision P5 解码失败，请使用 MPV 软件重映射"))
                    }
                    return
                }
                val nativeP7 = videoError && failed?.codecs?.let {
                    it.startsWith("dvhe.07", true) || it.startsWith("dvh1.07", true)
                } == true
                val convertedFailure = invalidRpu != null || (videoError && path.conversion(failed) != null)
                val next = when {
                    dvPath !== path || !path.allowConversion -> null
                    path.mode == DvConversionMode.DISABLED && nativeP7 && invalidRpu != null ->
                        DvConversionMode.HEVC_STRIP
                    path.mode == DvConversionMode.DISABLED && nativeP7 -> DoviBridge.getDv7FallbackMode(context)
                    path.mode == DvConversionMode.DV81 && convertedFailure -> DvConversionMode.HEVC_STRIP
                    else -> null
                }
                val originalHdr = dvPath === path && path.synthesizing && !path.synthesisFailed &&
                    (error as? ExoPlaybackException)?.rendererName == "MediaCodecVideoRenderer"
                val softwareRetry = videoError && dvPath === path && next == null &&
                    videoDecoderPreference != "hardwareOnly" && !path.softwareFailed &&
                    !path.forceSoftware && failed != null && CoveFfmpegVideoRenderer.codec(failed) != null
                if (next != null || softwareRetry || originalHdr) {
                    // 同一播放器重建媒体源，保留音轨、字幕覆盖、暂停状态和播放位置。
                    val position = player.currentPosition.coerceAtLeast(0)
                    val stage = if (originalHdr) {
                        path.synthesisFailed = true
                        path.synthesizing = false
                        if (path.synthesisStatus?.startsWith("Original HDR") != true) {
                            path.synthesisStatus = "Original HDR / decoder"
                        }
                        "original-hdr"
                    } else if (next != null) {
                        path.retryConversion(next)
                        "dv-${next.name}"
                    } else {
                        if ((error as? ExoPlaybackException)?.rendererName == "CoveFfmpegVideoRenderer") {
                            path.softwareFailed = true
                            path.interpolation?.decoderFailed()
                            "mediacodec"
                        } else {
                            path.forceSoftware = true
                            "ffmpeg-video"
                        }
                    }
                    path.fallbackReason = invalidRpu?.message ?: error.errorCodeName
                    retryPreparedSource = false
                    renderedVideo = false
                    firstFrameAtMs = null
                    videoDecoderName = null
                    videoHardware = null
                    emit(player, session, mapOf("type" to "retrying", "category" to "decoder",
                        "stage" to stage, "attempt" to 1, "delayMs" to 0))
                    player.setMediaSource(playbackSourceBuilder!!.invoke(playbackMediaItem!!), position)
                    player.prepare()
                    return
                }
                if (retryPreparedSource && !renderedVideo && error is ExoPlaybackException &&
                    error.type == ExoPlaybackException.TYPE_SOURCE) {
                    retryPreparedSource = false
                    emit(player, session, mapOf("type" to "preload_takeover_fallback", "reason" to "source_error"))
                    player.setMediaSource(playbackSourceBuilder!!.invoke(playbackMediaItem!!), startPositionMs)
                    player.prepare()
                    return
                }
                val playbackError = classifyError(error)
                val diagnostics = mapOf(
                    "errorCodeName" to error.errorCodeName,
                    "causes" to playbackCauseNames(error),
                    "failureFrames" to playbackFailureFrames(error),
                    "tsCompatibility" to tsCompatibility,
                    "renderer" to (error as? ExoPlaybackException)?.rendererName,
                    "renderedVideo" to renderedVideo,
                )
                Log.e(
                    TAG,
                    "player_error session=${session.id} errorCode=${error.errorCode} " +
                        "category=${playbackError.category} stage=${playbackError.stage} " +
                        "httpStatus=${findHttpResponseCode(error)} causes=${causeTypes(error)}",
                )
                val tsRuntimeFailure = remoteTs &&
                    error.errorCode == PlaybackException.ERROR_CODE_FAILED_RUNTIME_CHECK
                if (onExtensionFailure != null && (tsRuntimeFailure || isMediaExtensionFailure(error))) {
                    val position = player.currentPosition.coerceAtLeast(0)
                    if (tsRuntimeFailure) {
                        emit(player, session, diagnostics + mapOf(
                            "type" to "retrying", "attempt" to 1, "delayMs" to 0,
                            "category" to "runtime_check", "stage" to "ts-compatibility",
                        ))
                    }
                    retryHandler.post {
                        if (isCurrentSession(player, session) && playerView != null) onExtensionFailure(position)
                    }
                    return
                }
                if (playbackError.category == "subtitle" &&
                    recoverFromSubtitleFailure(player, session, error)
                ) return
                val videoFailure = error is ExoPlaybackException &&
                    error.type == ExoPlaybackException.TYPE_RENDERER &&
                    MimeTypes.isVideo(error.rendererFormat?.sampleMimeType) &&
                    (error.errorCode == PlaybackException.ERROR_CODE_DECODER_INIT_FAILED ||
                        error.errorCode == PlaybackException.ERROR_CODE_DECODING_FAILED)
                // 首帧可能早于 STATE_READY。直连在此窗口中断时仅重试一次，保留原播放地址。
                val earlyStreamFailure = !tsRuntimeFailure && playbackError.category == "unknown" &&
                    reportContext?.playMethod == "DirectStream" &&
                    firstFrameAtMs?.let { SystemClock.elapsedRealtime() - it < 5_000L } == true
                if ((videoFailure || earlyStreamFailure) && renderedVideo && !runtimeRetryUsed) {
                    runtimeRetryUsed = true
                    emit(player, session, diagnostics + mapOf("type" to "retrying", "attempt" to 1,
                        "category" to playbackError.category,
                        "stage" to if (earlyStreamFailure) "after-first-frame" else "decoder",
                        "delayMs" to RETRY_DELAY_MS))
                    scheduleRetry(player, session)
                    return
                }
                if ((videoFailure && videoDecoderPreference != "hardwareOnly" || !videoFailure && playbackError.stage == "decoder") &&
                    recoverFromDecoderFailure(context, player, session, error, excludedDecoders)
                ) return
                if (playbackError.retryable && retryAttempts < MAX_NETWORK_RETRIES) {
                    retryAttempts += 1
                    val context = appContext
                    val waitForNetwork = playbackError.category == "network" &&
                        context != null && !hasDefaultNetwork(context)
                    val retryDelayMs = if (waitForNetwork) NETWORK_WAIT_TIMEOUT_MS else RETRY_DELAY_MS
                    emit(
                        player,
                        session,
                        mapOf(
                            "type" to "retrying",
                            "attempt" to retryAttempts,
                            "category" to playbackError.category,
                            "stage" to playbackError.stage,
                            "delayMs" to retryDelayMs,
                            "message" to "${playbackError.message} 正在重试 ($retryAttempts/$MAX_NETWORK_RETRIES)。",
                        ),
                    )
                    if (waitForNetwork && context != null) {
                        waitForNetworkRetry(context, player, session)
                    } else {
                        scheduleRetry(player, session)
                    }
                } else {
                    cancelNetworkRetry()
                    retryTask?.let(retryHandler::removeCallbacks)
                    retryTask = null
                    appContext?.let { PlaybackService.stop(it, player) }
                    emit(
                        player,
                        session,
                        diagnostics + mapOf(
                            "type" to "error",
                            "category" to playbackError.category,
                            "stage" to if (renderedVideo && playbackError.category == "unknown")
                                "after-first-frame" else playbackError.stage,
                            "message" to playbackError.message,
                            "retryable" to playbackError.retryable,
                            "attempts" to retryAttempts + (if (runtimeRetryUsed || tsCompatibility) 1 else 0),
                        ),
                    )
                }
            }
        })
        fun loadResourceKind(info: LoadEventInfo, data: MediaLoadData): String? {
            val requestedUri = info.dataSpec.uri
            if (requestedUri.toString() == url) return "primary"
            if (subtitleConfigurations.any { it.uri == requestedUri }) return "sidecar_subtitle"
            if (!hlsSource) {
                if (!dashSource) return null
                if (data.dataType == C.DATA_TYPE_MANIFEST) return "dash_manifest"
                val prefix = when (data.dataType) {
                    C.DATA_TYPE_MEDIA_INITIALIZATION -> "dash_init"
                    C.DATA_TYPE_MEDIA -> "dash"
                    else -> return null
                }
                val track = when (data.trackType) {
                    C.TRACK_TYPE_VIDEO -> "video"
                    C.TRACK_TYPE_AUDIO -> "audio"
                    C.TRACK_TYPE_TEXT -> "subtitle"
                    else -> return null
                }
                return "${prefix}_$track"
            }
            return when {
                data.dataType == C.DATA_TYPE_MANIFEST -> "hls_playlist"
                data.dataType == C.DATA_TYPE_MEDIA -> when (data.trackType) {
                    C.TRACK_TYPE_DEFAULT -> "hls_main"
                    C.TRACK_TYPE_VIDEO -> "hls_video"
                    C.TRACK_TYPE_AUDIO -> "hls_audio"
                    C.TRACK_TYPE_TEXT -> "hls_subtitle"
                    else -> null
                }
                data.dataType == C.DATA_TYPE_DRM -> when (data.trackType) {
                    C.TRACK_TYPE_DEFAULT -> "hls_key_main"
                    C.TRACK_TYPE_VIDEO -> "hls_key_video"
                    C.TRACK_TYPE_AUDIO -> "hls_key_audio"
                    C.TRACK_TYPE_TEXT -> "hls_key_subtitle"
                    else -> null
                }
                else -> null
            }
        }
        player.addAnalyticsListener(object : AnalyticsListener {
            override fun onLoadStarted(
                eventTime: AnalyticsListener.EventTime,
                loadEventInfo: LoadEventInfo,
                mediaLoadData: MediaLoadData,
                retryCount: Int,
            ) {
                if (!isCurrentSession(player, session) || retryCount == 0) return
                val resourceKind = loadResourceKind(loadEventInfo, mediaLoadData) ?: return
                emit(
                    player,
                    session,
                    mapOf(
                        "type" to "loadRetry",
                        "resourceKind" to resourceKind,
                        "attempt" to retryCount,
                    ),
                )
            }

            override fun onLoadError(
                eventTime: AnalyticsListener.EventTime,
                loadEventInfo: LoadEventInfo,
                mediaLoadData: MediaLoadData,
                error: IOException,
                wasCanceled: Boolean,
            ) {
                if (!isCurrentSession(player, session)) return
                val resourceKind = loadResourceKind(loadEventInfo, mediaLoadData) ?: return
                val isPrimary = resourceKind == "primary"
                val responseCode = findHttpResponseCode(error)
                val category = when (responseCode) {
                    401 -> "authentication"
                    403 -> "forbidden"
                    404, 410 -> if (isPrimary) "stream_expired" else "source_load"
                    429 -> "server_busy"
                    in 500..599 -> if (isPrimary && reportContext?.playMethod == "Transcode") {
                        "transcode"
                    } else {
                        "server_unavailable"
                    }
                    else -> if (hasNetworkCause(error)) "network" else "source_load"
                }
                emit(
                    player,
                    session,
                    mapOf(
                        "type" to "loadError",
                        "errorType" to diagnosticLoadErrorType(error),
                        "category" to category,
                        "resourceKind" to resourceKind,
                        "stage" to if (isPrimary) {
                            if (reportContext?.playMethod == "Transcode") "server-transcode"
                            else "source-open"
                        } else {
                            resourceKind.replace('_', '-')
                        },
                        "responseCode" to responseCode,
                        "loadCanceled" to wasCanceled,
                    ),
                )
            }

            override fun onBandwidthEstimate(
                eventTime: AnalyticsListener.EventTime,
                totalLoadTimeMs: Int,
                totalBytesLoaded: Long,
                bitrateEstimate: Long,
            ) {
                if (!isCurrentSession(player, session)) return
                inputBitrate = bitrateEstimate.takeIf { it > 0L && totalBytesLoaded > 0L }
            }

            override fun onVideoDecoderInitialized(
                eventTime: AnalyticsListener.EventTime,
                decoderName: String,
                initializedTimestampMs: Long,
                initializationDurationMs: Long,
            ) {
                if (!isCurrentSession(player, session)) return
                videoDecoderName = decoderName
                val mime = player.videoFormat?.sampleMimeType
                val codecs = mime?.let {
                    runCatching { MediaCodecSelector.DEFAULT.getDecoderInfos(it, false, false) }.getOrNull()
                }
                val selected = codecs?.firstOrNull { it.name == decoderName }
                videoHardware = when {
                    decoderName.startsWith("ffmpeg-") -> false
                    selected?.hardwareAccelerated == true -> true
                    selected?.softwareOnly == true -> false
                    else -> null
                }
                videoHardwareAvailable = codecs?.takeIf { it.isNotEmpty() }?.any { it.hardwareAccelerated }
                emitPlaybackSnapshot(player, session)
            }

            override fun onAudioTrackInitialized(
                eventTime: AnalyticsListener.EventTime,
                audioTrackConfig: androidx.media3.exoplayer.audio.AudioSink.AudioTrackConfig,
            ) {
                if (!isCurrentSession(player, session)) return
                val encoding = when (audioTrackConfig.encoding) {
                    2, 3, 4, 21, 22 -> "PCM"
                    5 -> "AC3 passthrough"
                    6 -> "E-AC3 passthrough"
                    7 -> "DTS passthrough"
                    8 -> "DTS-HD passthrough"
                    13 -> "IEC61937"
                    14 -> "TrueHD passthrough"
                    18 -> "E-AC3 JOC passthrough"
                    else -> "encoding ${audioTrackConfig.encoding}"
                }
                outputAudio = "$encoding / ${audioTrackConfig.sampleRate} Hz / ${Integer.bitCount(audioTrackConfig.channelConfig)} ch"
                emitPlaybackSnapshot(player, session)
            }

            override fun onAudioDecoderInitialized(
                eventTime: AnalyticsListener.EventTime,
                decoderName: String,
                initializedTimestampMs: Long,
                initializationDurationMs: Long,
            ) {
                if (!isCurrentSession(player, session)) return
                if (normalize) normalization.attach(player.audioSessionId, if (boostDialogue) 2 else player.audioFormat?.channelCount)
                audioDecoderName = decoderName
                emitPlaybackSnapshot(player, session)
            }

            override fun onDroppedVideoFrames(
                eventTime: AnalyticsListener.EventTime,
                droppedFrames: Int,
                elapsedMs: Long,
            ) {
                if (!isCurrentSession(player, session)) return
                droppedVideoFrames += droppedFrames.coerceAtLeast(0).toLong()
                emitPlaybackSnapshot(player, session)
            }
        })
        val mediaItem = MediaItem.Builder()
            .setUri(url)
            .apply {
                sourceMimeType?.trim()?.takeIf { it.isNotEmpty() }?.let { mimeType ->
                    setMimeType(mimeType)
                }
            }
            .setMediaMetadata(
                androidx.media3.common.MediaMetadata.Builder()
                    .setTitle(title)
                    .setSubtitle(subtitle)
                    .setArtworkUri(artworkUri?.let(android.net.Uri::parse))
                    .build(),
            )
            .setSubtitleConfigurations(subtitleConfigurations)
            .build()
        playbackMediaItem = mediaItem
        playbackSourceBuilder = { item ->
            buildPlaybackSource(
                item,
                mediaSourceFactory,
                subtitleDataSourceFactory,
                subtitleParserFactory,
                session.generation,
                localSubtitleFactory = SubtitleSizeLimitDataSourceFactory(
                    FileDataSource.Factory(), subtitlePolicy.maximumSubtitleBytes,
                ),
                manifestFactory = if (offlineOnly) subtitleDataSourceFactory else upstreamFactory,
            )
        }
        val initialSource = if (preparedSource == null) {
            playbackSourceBuilder!!.invoke(mediaItem)
        } else {
            buildPlaybackSource(
                mediaItem, mediaSourceFactory, subtitleDataSourceFactory, subtitleParserFactory,
                session.generation, preparedSource,
                localSubtitleFactory = SubtitleSizeLimitDataSourceFactory(FileDataSource.Factory(), subtitlePolicy.maximumSubtitleBytes),
            )
        }
        if (takeover != null) emit(player, session, mapOf(
            "type" to if (preparedSource != null) "preload_takeover_hit" else "preload_takeover_fallback",
            "reason" to takeover,
        ))
        if (startPositionMs > 0) {
            player.setMediaSource(initialSource, startPositionMs)
        } else {
            player.setMediaSource(initialSource)
        }
        emit(player, session, mapOf("type" to "engineOpening"))
        player.prepare()
        Log.i(TAG, "prepare_called session=${session.id}")
        player.playWhenReady = true
        startPlaybackSnapshots(player, session)
        if (mediaSessionEnabled) {
            appContext?.let { appContext ->
                reportContext?.let { PlaybackService.start(appContext, player, it) }
            }
        }
        return player
    }

    @Suppress("DEPRECATION")
    private fun buildPlaybackSource(
        mediaItem: MediaItem,
        defaultFactory: DefaultMediaSourceFactory,
        dataSourceFactory: DataSource.Factory,
        subtitleParserFactory: SubtitleParser.Factory,
        generation: Long,
        preparedSource: MediaSource? = null,
        manifestFactory: DataSource.Factory = dataSourceFactory,
        localSubtitleFactory: DataSource.Factory = dataSourceFactory,
    ): MediaSource {
        val contentItem = mediaItem.buildUpon()
            .setSubtitleConfigurations(emptyList())
            .build()
        val uri = checkNotNull(contentItem.localConfiguration).uri
        val contentSource = preparedSource?.also {
            if (it.canUpdateMediaItem(contentItem)) it.updateMediaItem(contentItem)
        } ?: if (
            isHlsSource(
                uri.toString(),
                contentItem.localConfiguration?.mimeType,
            )
        ) {
            HlsMediaSource.Factory(androidx.media3.exoplayer.hls.HlsDataSourceFactory { type ->
                if (type == C.DATA_TYPE_MEDIA || type == C.DATA_TYPE_MEDIA_INITIALIZATION) {
                    dataSourceFactory.createDataSource()
                } else manifestFactory.createDataSource()
            })
                .setSubtitleParserFactory(subtitleParserFactory)
                .setExtractorFactory(
                    HlsTimestampObserver(DefaultHlsExtractorFactory()) { offsetUs ->
                        onHlsSubtitleOffset(generation, offsetUs)
                    },
                )
                .createMediaSource(contentItem)
        } else if (isDashSource(uri.toString(), contentItem.localConfiguration?.mimeType)) {
            androidx.media3.exoplayer.dash.DashMediaSource.Factory(
                androidx.media3.exoplayer.dash.DefaultDashChunkSource.Factory(dataSourceFactory), manifestFactory,
            ).setSubtitleParserFactory(subtitleParserFactory).createMediaSource(contentItem)
        } else {
            defaultFactory.createMediaSource(contentItem)
        }
        val embedded = SubtitleOffsetMediaSource(
            contentSource,
            manualSubtitleOffsetUs,
            textTracksOnly = true,
            videoOffset = { -audioDelayUs },
        )
        val sidecars = mediaItem.localConfiguration.orEmptySubtitleConfigurations()
            .filterNot { it.uri in failedSubtitleUris }
            .map { configuration ->
                val format = Format.Builder()
                    .setId(configuration.id)
                    .setSampleMimeType(configuration.mimeType)
                    .setLanguage(configuration.language)
                    .setLabel(configuration.label)
                    .setSelectionFlags(configuration.selectionFlags)
                    .setRoleFlags(configuration.roleFlags)
                    .build()
                // 可解析的外挂字幕必须在提取阶段转换为 cues；新版 TextRenderer 不再默认解码原始文本。
                // 离线视频缓存使用固定键，文件字幕必须独立读取。
                val sidecarFactory = if (offlineOnly && configuration.uri.scheme == "file") {
                    localSubtitleFactory
                } else dataSourceFactory
                val source = if (subtitleParserFactory.supportsFormat(format)) {
                    ProgressiveMediaSource.Factory(
                        sidecarFactory,
                        ExtractorsFactory {
                            arrayOf(SubtitleExtractor(subtitleParserFactory.create(format), format))
                        },
                    ).createMediaSource(MediaItem.fromUri(configuration.uri))
                } else {
                    // 保留不支持格式的轨道信息，由播放器报告其支持状态。
                    SingleSampleMediaSource.Factory(sidecarFactory)
                        .setTreatLoadErrorsAsEndOfStream(false)
                        .createMediaSource(configuration, C.TIME_UNSET)
                }
                SubtitleOffsetMediaSource(
                    source,
                    hlsSubtitleOffsetUs + manualSubtitleOffsetUs,
                    textTracksOnly = false,
                    subtitleUri = configuration.uri,
                )
            }
        embeddedSubtitleOffsetSource = embedded
        sidecarSubtitleOffsetSources = sidecars
        return if (sidecars.isEmpty()) {
            embedded
        } else {
            MergingMediaSource(embedded, *sidecars.toTypedArray())
        }
    }

    private fun MediaItem.LocalConfiguration?.orEmptySubtitleConfigurations():
        List<MediaItem.SubtitleConfiguration> = this?.subtitleConfigurations ?: emptyList()

    private fun onHlsSubtitleOffset(generation: Long, offsetUs: Long) {
        retryHandler.post {
            if (activeSession?.generation != generation || offsetUs == hlsSubtitleOffsetUs) return@post
            hlsSubtitleOffsetUs = offsetUs
            applySubtitleOffsets()
        }
    }

    private fun setSubtitleDelay(delayMilliseconds: Long) {
        val offsetUs = delayMilliseconds.coerceIn(-10_000L, 10_000L) * 1000L
        if (manualSubtitleOffsetUs == offsetUs) return
        manualSubtitleOffsetUs = offsetUs
        applySubtitleOffsets()
    }

    private fun applySubtitleOffsets() {
        libass?.setOffsets(manualSubtitleOffsetUs, hlsSubtitleOffsetUs)
        val embedded = embeddedSubtitleOffsetSource
        val sidecars = sidecarSubtitleOffsetSources
        val embeddedOffsetUs = manualSubtitleOffsetUs
        val sidecarOffsetUs = hlsSubtitleOffsetUs + manualSubtitleOffsetUs
        val player = exoPlayer ?: return
        val parameters = player.trackSelectionParameters
        Handler(player.playbackLooper).post {
            embedded?.updateOffsetUs(embeddedOffsetUs)
            sidecars.forEach { it.updateOffsetUs(sidecarOffsetUs) }
            retryHandler.post {
                if (exoPlayer !== player ||
                    parameters.disabledTrackTypes.contains(C.TRACK_TYPE_TEXT)
                ) {
                    return@post
                }
                player.trackSelectionParameters = parameters.buildUpon()
                    .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
                    .build()
                player.trackSelectionParameters = parameters
            }
        }
    }

    private fun playbackCodecSelector(
        videoDecoderPreference: String,
        audioDecoderPreference: String,
        excludedDecoders: Set<String>,
        extensions: Boolean,
    ): MediaCodecSelector {
        // 部分 Pixel / Tensor 的系统 E-AC3 解码器会无声，保留显式硬解选择。
        val tensor = Build.VERSION.SDK_INT >= 31 && (Build.SOC_MODEL.startsWith("Tensor", true) ||
            Build.SOC_MODEL.startsWith("GS", true))
        val pixel = Build.MANUFACTURER.equals("Google", true) && Build.MODEL.contains("Pixel", true)
        return MediaCodecSelector { mimeType, requiresSecureDecoder, requiresTunnelingDecoder ->
            if (extensions && (pixel || tensor) && audioDecoderPreference == "automatic" && !requiresSecureDecoder &&
                (mimeType == MimeTypes.AUDIO_E_AC3 || mimeType == MimeTypes.AUDIO_E_AC3_JOC) &&
                androidx.media3.decoder.ffmpeg.FfmpegLibrary.supportsFormat(mimeType)
            ) return@MediaCodecSelector emptyList()
            val candidates = MediaCodecSelector.DEFAULT.getDecoderInfos(
                mimeType,
                requiresSecureDecoder,
                requiresTunnelingDecoder,
            ).filterNot { it.name in excludedDecoders }
            if (MimeTypes.isVideo(mimeType)) return@MediaCodecSelector videoCodecs(candidates, videoDecoderPreference)
            if (!MimeTypes.isAudio(mimeType)) return@MediaCodecSelector candidates
            when (audioDecoderPreference) {
                "preferHardware" -> candidates.sortedByDescending { it.hardwareAccelerated }
                "preferSoftware" -> candidates.sortedBy { it.hardwareAccelerated }
                else -> candidates
            }
        }
    }

    private fun renderersFactory(
        context: Context, path: DvPlaybackPath,
        videoDecoderPreference: String,
        audioDecoderPreference: String,
        excludedDecoders: Set<String>,
        boostDialogue: Boolean,
        normalizeMovies: Boolean,
    ): DefaultRenderersFactory {
        val selector = playbackCodecSelector(
            videoDecoderPreference, audioDecoderPreference, excludedDecoders, extensions = true,
        )
        val gain = VolumeGainProcessor()
        volumeGain = gain
        return Media3FfmpegRenderersFactory(context, audioDecoderPreference, boostDialogue, normalizeMovies, gain, ::needsPcm, path)
            .setMediaCodecSelector(selector)
            .setEnableDecoderFallback(videoDecoderPreference != "hardwareOnly")
            .experimentalSetEnableMediaCodecVideoRendererPrewarming(true)
    }

    @Volatile var mobileLimitBytes = 0

    private fun loadControlFor(
        context: Context, url: String, offlineOnly: Boolean, profile: String,
        preset: String,
        startupBufferSeconds: Int,
        hlsPrefetch: Boolean,
        bufferTimeLimitSeconds: Int,
        bufferByteLimit: Int,
    ): LoadControl {
        val (minBufferMs, maxBufferMs) = when (preset) {
            "dataSaver" -> 5_000 to 15_000
            "lessStalls" -> 30_000 to 90_000
            else -> 15_000 to 60_000
        }
        val (bufferForPlaybackMs, bufferForPlaybackAfterRebufferMs) =
            startupBuffers(context, Uri.parse(url), offlineOnly, profile)
        val presetMaximumMs = if (hlsPrefetch) maxOf(maxBufferMs, 30_000) else maxBufferMs
        val explicitMaximumMs = minOf(presetMaximumMs, bufferTimeLimitSeconds.coerceIn(15, 90) * 1_000)
        val requestedStartupMs = startupBufferSeconds.coerceIn(0, 15) * 1_000
        val boundedMinimumMs = minOf(
            maxOf(minBufferMs, requestedStartupMs, if (hlsPrefetch) 30_000 else 0),
            explicitMaximumMs,
        )
        val control = DefaultLoadControl.Builder()
            .setBufferDurationsMs(
                boundedMinimumMs,
                explicitMaximumMs,
                if (requestedStartupMs == 0) bufferForPlaybackMs else requestedStartupMs,
                bufferForPlaybackAfterRebufferMs,
            )
            .setTargetBufferBytes(memoryBoundBytes(context, bufferByteLimit))
            .setPrioritizeTimeOverSizeThresholdsForStreaming(false)
            .setBackBuffer(minOf(explicitMaximumMs, MAX_BACK_BUFFER_MS), true)
            .build()
        // Kotlin 的 by 不转发 Java 默认方法。Media3 默认实现会调用已废弃的无参方法并抛异常。
        return object : LoadControl {
            override fun onPrepared(playerId: PlayerId) = control.onPrepared(playerId)
            override fun onStopped(playerId: PlayerId) = control.onStopped(playerId)
            override fun onReleased(playerId: PlayerId) = control.onReleased(playerId)
            override fun getAllocator(playerId: PlayerId) = control.getAllocator(playerId)
            override fun getBackBufferDurationUs(playerId: PlayerId) = control.getBackBufferDurationUs(playerId)
            override fun retainBackBufferFromKeyframe(playerId: PlayerId) = control.retainBackBufferFromKeyframe(playerId)
            override fun onTracksSelected(parameters: LoadControl.Parameters, trackGroups: TrackGroupArray,
                trackSelections: Array<out ExoTrackSelection?>) = control.onTracksSelected(parameters, trackGroups, trackSelections)
            override fun shouldContinuePreloading(playerId: PlayerId, timeline: Timeline,
                mediaPeriodId: MediaSource.MediaPeriodId, bufferedDurationUs: Long) =
                control.shouldContinuePreloading(playerId, timeline, mediaPeriodId, bufferedDurationUs)

            private fun reachedLimit(params: LoadControl.Parameters): Boolean {
                val limit = mobileLimitBytes
                if (limit <= 0) return false
                // 保留少量前向缓冲，避免已播回退缓存占满上限后无法恢复。
                return params.bufferedDurationUs >= 10_000_000L ||
                    (params.bufferedDurationUs >= 2_000_000L && control.getAllocator(params.playerId).totalBytesAllocated >= limit)
            }
            override fun shouldContinueLoading(parameters: LoadControl.Parameters): Boolean =
                !reachedLimit(parameters) && control.shouldContinueLoading(parameters)

            override fun shouldStartPlayback(parameters: LoadControl.Parameters): Boolean =
                reachedLimit(parameters) || control.shouldStartPlayback(parameters)
        }
    }

    fun play() {
        val player = exoPlayer ?: return
        if (player.playerError != null) {
            retry()
        } else {
            player.play()
        }
    }
    fun pause() = exoPlayer?.pause()
    fun seekBy(offsetMs: Long) {
        val player = exoPlayer ?: return
        val duration = player.duration.takeIf { it != C.TIME_UNSET } ?: Long.MAX_VALUE
        val position = (player.currentPosition + offsetMs).coerceIn(0, duration)
        val wasPlaying = player.isPlaying
        player.seekTo(position)
        if (wasPlaying) player.play()
        emitCurrent(mapOf("type" to "position", "value" to position))
    }

    fun seekTo(positionMs: Long) {
        val player = exoPlayer ?: return
        val duration = player.duration.takeIf { it != C.TIME_UNSET } ?: Long.MAX_VALUE
        val position = positionMs.coerceIn(0, duration)
        val wasPlaying = player.isPlaying
        player.seekTo(position)
        if (wasPlaying) player.play()
        emitCurrent(mapOf("type" to "position", "value" to position))
    }
    fun thumbnail(positionMs: Long, result: MethodChannel.Result) {
        val url = thumbnailUrl
        if (offlineOnly || url.isNullOrBlank()) {
            result.success(null)
            return
        }
        val headers = thumbnailHeaders
        val session = thumbnailSession
        val key = (positionMs / 1000).toInt()
        thumbnailCache.get(key)?.let {
            result.success(it)
            return
        }
        synchronized(thumbnailRequests) {
            thumbnailRequests[key]?.add(result)?.let { return }
            thumbnailRequests[key] = mutableListOf(result)
        }
        thumbnailExecutor.execute {
            val bytes = runCatching {
                decodeFrame(url, headers, positionMs)?.toPreviewBytes()
            }.getOrNull()
            snapshotHandler.post {
                if (session != thumbnailSession) return@post
                if (bytes != null) thumbnailCache.put(key, bytes)
                val requests = synchronized(thumbnailRequests) {
                    thumbnailRequests.remove(key).orEmpty()
                }
                requests.forEach { it.success(bytes) }
            }
        }
    }

    fun exportFrame(positionMs: Long, callback: (DecodedFrameExport) -> Unit) {
        val url = thumbnailUrl
        if (offlineOnly || url.isNullOrBlank() || exoPlayer == null) {
            callback(DecodedFrameExport(FrameExportStatus.UNSUPPORTED))
            return
        }
        val headers = thumbnailHeaders
        val session = thumbnailSession
        captureDisplayedFrame { displayedFrame ->
            if (session != thumbnailSession) {
                displayedFrame?.recycle()
                callback(DecodedFrameExport(FrameExportStatus.UNSUPPORTED))
            } else if (displayedFrame != null) {
                callback(DecodedFrameExport(FrameExportStatus.READY, displayedFrame))
            } else {
                decodeExportFrame(url, headers, positionMs, session, callback)
            }
        }
    }

    private fun captureDisplayedFrame(callback: (Bitmap?) -> Unit) {
        when (val surface = playerView?.videoSurfaceView) {
            is TextureView -> {
                callback(surface.bitmap)
            }
            is SurfaceView -> {
                if (surface.width <= 0 || surface.height <= 0 || !surface.holder.surface.isValid) {
                    callback(null)
                    return
                }
                val bitmap = Bitmap.createBitmap(surface.width, surface.height, Bitmap.Config.ARGB_8888)
                PixelCopy.request(surface, bitmap, { result ->
                    if (result == PixelCopy.SUCCESS) {
                        callback(bitmap)
                    } else {
                        bitmap.recycle()
                        callback(null)
                    }
                }, snapshotHandler)
            }
            else -> callback(null)
        }
    }

    private fun decodeExportFrame(
        url: String,
        headers: Map<String, String>,
        positionMs: Long,
        session: Long,
        callback: (DecodedFrameExport) -> Unit,
    ) {
        thumbnailExecutor.execute {
            val frame = runCatching {
                decodeFrame(url, headers, positionMs)
            }.getOrNull()
            snapshotHandler.post {
                if (session != thumbnailSession) {
                    frame?.recycle()
                    callback(DecodedFrameExport(FrameExportStatus.UNSUPPORTED))
                } else if (frame == null) {
                    callback(DecodedFrameExport(FrameExportStatus.FAILED))
                } else {
                    callback(DecodedFrameExport(FrameExportStatus.READY, frame))
                }
            }
        }
    }

    private fun decodeFrame(
        url: String,
        headers: Map<String, String>,
        positionMs: Long,
    ): Bitmap? {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(
                url,
                HashMap(CoveNetworkPolicy.withUserAgent(headers)),
            )
            retriever.getFrameAtTime(
                positionMs * 1000,
                MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
            )
        } finally {
            retriever.release()
        }
    }

    private fun Bitmap.toPreviewBytes(): ByteArray {
        val scaled = if (width > 320) {
            Bitmap.createScaledBitmap(this, 320, (height * 320 / width).coerceAtLeast(1), true)
        } else {
            this
        }
        return ByteArrayOutputStream().use { output ->
            scaled.compress(Bitmap.CompressFormat.JPEG, 75, output)
            if (scaled !== this) scaled.recycle()
            output.toByteArray()
        }.also { recycle() }
    }

    fun emitEngineFallback(sessionId: String) {
        val player = exoPlayer ?: return
        val session = activeSession ?: return
        if (session.id != sessionId) return
        emit(player, session, mapOf("type" to "engineFallback"))
    }

    fun position(): Long = exoPlayer?.currentPosition ?: 0
    fun duration(): Long = (exoPlayer?.duration ?: 0).coerceAtLeast(0)
    fun retry() {
        cancelNetworkRetry()
        retryTask?.let(retryHandler::removeCallbacks)
        retryTask = null
        retryAttempts = 0
        val player = exoPlayer ?: return
        if (mediaSessionEnabled) {
            appContext?.let { context ->
                reportContext?.let { PlaybackService.start(context, player, it) }
            }
        }
        player.prepare()
        player.play()
    }

    fun recoverAfterResume() {
        resumeRecoveryTask?.let(retryHandler::removeCallbacks)
        val player = exoPlayer ?: return
        val session = activeSession ?: return
        val task = object : Runnable {
            override fun run() {
                if (!isCurrentSession(player, session) || resumeRecoveryTask !== this) return
                resumeRecoveryTask = null
                val bufferedAheadMs = player.bufferedPosition - player.currentPosition
                if (player.playbackState != Player.STATE_BUFFERING ||
                    !player.playWhenReady ||
                    player.isCurrentMediaItemLive ||
                    player.playerError != null ||
                    bufferedAheadMs < RESUME_RECOVERY_MIN_BUFFER_MS
                ) return
                val positionMs = player.currentPosition
                Log.w(
                    TAG,
                    "resume_wedge_recovery session=${session.id} positionMs=$positionMs " +
                        "bufferedAheadMs=$bufferedAheadMs",
                )
                emit(
                    player,
                    session,
                    mapOf("type" to "retrying", "category" to "resume_stall"),
                )
                player.prepare()
                if (positionMs > 0) player.seekTo(positionMs)
                player.playWhenReady = true
            }
        }
        resumeRecoveryTask = task
        retryHandler.postDelayed(task, RESUME_RECOVERY_DELAY_MS)
    }

    fun setAudioDelay(session: String?, milliseconds: Int): Boolean {
        if (session == null || activeSession?.id != session) return false
        audioDelayUs = milliseconds.coerceIn(-2000, 2000) * 1000L
        return true
    }

    private fun needsPcm() = forcePcm || bluetooth || desiredSpeed != 1f

    fun setBluetooth(value: Boolean) {
        val before = needsPcm()
        bluetooth = value
        if (before != needsPcm()) reselectAudio()
    }

    private fun reselectAudio() {
        val player = exoPlayer ?: return
        val selector = player.trackSelector as? androidx.media3.exoplayer.trackselection.DefaultTrackSelector
        if (needsPcm() && selector?.parameters?.tunnelingEnabled == true) {
            selector.setParameters(selector.buildUponParameters().setTunnelingEnabled(false))
        }
        val parameters = player.trackSelectionParameters
        if (C.TRACK_TYPE_AUDIO in parameters.disabledTrackTypes) return
        player.trackSelectionParameters = parameters.buildUpon().setTrackTypeDisabled(C.TRACK_TYPE_AUDIO, true).build()
        player.trackSelectionParameters = parameters
    }

    fun setSpeed(speed: Double) {
        val before = needsPcm()
        desiredSpeed = speed.toFloat().coerceIn(0.25f, 8.0f)
        dvPath?.interpolation?.normalSpeed = desiredSpeed == 1f
        if (before != needsPcm()) reselectAudio()
        exoPlayer?.playbackParameters = PlaybackParameters(desiredSpeed)
    }

    fun setSeekMode(mode: String) {
        desiredSeekMode = mode
        exoPlayer?.setSeekParameters(
            if (desiredSeekMode == "fast") {
                SeekParameters.CLOSEST_SYNC
            } else {
                SeekParameters.EXACT
            },
        )
    }

    fun setScrubbingMode(enabled: Boolean) {
        val player = exoPlayer ?: return
        if (enabled) {
            player.setScrubbingModeParameters(
                ScrubbingModeParameters.Builder()
                    .setDisabledTrackTypes(setOf(C.TRACK_TYPE_AUDIO, C.TRACK_TYPE_METADATA))
                    .setShouldIncreaseCodecOperatingRate(true)
                    .setAllowSkippingMediaCodecFlush(true)
                    .setShouldEnableDynamicScheduling(true)
                    .build(),
            )
        }
        player.setScrubbingModeEnabled(enabled)
    }

    fun setResizeMode(mode: String) {
        desiredResizeMode = mode
        playerView?.resizeMode = resizeModeFor(desiredResizeMode)
    }

    fun setSubtitleStyle(
        scale: Float,
        bold: Boolean,
        bottomPadding: Float,
        topPadding: Float,
        backgroundColor: Int,
        backgroundOpacity: Float,
        delayMilliseconds: Long,
        color: Int,
        opacity: Float,
        outlineSize: Float,
        shadowOffset: Float,
        fontPath: String?,
    ) {
        setSubtitleDelay(delayMilliseconds)
        libass?.setFontScale(scale.coerceIn(.5f, 2f))
        libass?.setCustomFontPath(fontPath)
        appContext?.let { context ->
            subtitleTypeface = coveSubtitleTypeface(
                context,
                subtitleFallbackFontAsset,
                fontPath,
            )
        }
        playerView?.subtitleView?.apply {
            applyCoveSubtitleStyle(
                scale,
                bold,
                bottomPadding,
                topPadding,
                backgroundColor,
                backgroundOpacity,
                color,
                opacity,
                outlineSize,
                shadowOffset,
                subtitleTypeface,
            )
        }
    }

    private fun applyPendingSubtitleRestore(player: ExoPlayer, tracks: Tracks) {
        val id = pendingSubtitleRestoreId ?: return
        val matches = tracks.groups.flatMap { group ->
            if (group.type != C.TRACK_TYPE_TEXT) emptyList()
            else (0 until group.length).mapNotNull { index ->
                if (group.isTrackSupported(index) &&
                    group.getTrackFormat(index).id?.substringAfter(':') == id) {
                    group to index
                } else null
            }
        }
        if (matches.size != 1) return
        val (group, index) = matches.single()
        pendingSubtitleRestoreId = null
        player.trackSelectionParameters = player.trackSelectionParameters.buildUpon()
            .clearOverridesOfType(C.TRACK_TYPE_TEXT)
            .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
            .addOverride(TrackSelectionOverride(group.mediaTrackGroup, index))
            .build()
    }

    fun cancelPendingSubtitleSelection(
        expectedSessionId: String?, restoreTrackId: String?, restore: Boolean,
    ): Boolean {
        if (expectedSessionId == null || activeSession?.id != expectedSessionId) return false
        val generation = ++subtitleRestoreGeneration
        pendingSidecarSelection = null
        pendingSubtitleRestoreId = if (restore) restoreTrackId else null
        if (restore) {
            val player = exoPlayer ?: return false
            initialTrackSelections += C.TRACK_TYPE_TEXT
            player.trackSelectionParameters = player.trackSelectionParameters.buildUpon()
                .clearOverridesOfType(C.TRACK_TYPE_TEXT)
                .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
                .build()
            applyPendingSubtitleRestore(player, player.currentTracks)
            if (restoreTrackId != null && pendingSubtitleRestoreId == restoreTrackId) {
                val session = activeSession
                retryHandler.postDelayed({
                    if (activeSession == session && subtitleRestoreGeneration == generation &&
                        pendingSubtitleRestoreId == restoreTrackId) {
                        pendingSubtitleRestoreId = null
                        emitCurrent(mapOf("type" to "subtitleRestoreError"))
                    }
                }, 5_000L)
            }
        }
        return true
    }

    fun addSubtitle(
        url: String,
        label: String,
        codec: String?,
        selectedByDefault: Boolean,
        automatic: Boolean = false,
    ): Boolean {
        val player = exoPlayer ?: return false
        val current = playbackMediaItem ?: player.currentMediaItem ?: return false
        val sourceBuilder = playbackSourceBuilder ?: return false
        if (url.isBlank()) return false
        val uri = Uri.parse(url)
        val existing = subtitleConfigurations.firstOrNull { it.uri == uri }
        if (existing != null && !failedSubtitleUris.remove(uri)) {
            if (selectedByDefault) {
                val id = existing.id ?: return false
                val group = player.currentTracks.groups.firstOrNull { trackGroup ->
                    trackGroup.type == C.TRACK_TYPE_TEXT && trackGroup.length == 1 &&
                        trackGroup.getTrackFormat(0).id?.substringAfter(':') == id
                } ?: return false
                pendingSidecarSelection = null
                initialTrackSelections += C.TRACK_TYPE_TEXT
                player.trackSelectionParameters = player.trackSelectionParameters.buildUpon()
                    .clearOverridesOfType(C.TRACK_TYPE_TEXT)
                    .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
                    .addOverride(TrackSelectionOverride(group.mediaTrackGroup, 0))
                    .build()
                emitCurrentTracks()
            }
            return true
        }
        val subtitle = (existing?.buildUpon() ?: MediaItem.SubtitleConfiguration.Builder(uri)
            .setId("sidecar-${subtitleConfigurations.size}")
            .setLabel(label.ifBlank { "外挂字幕" })
            .setMimeType(codec?.let(::subtitleMimeType) ?: subtitleMimeTypeForUrl(url)))
            .setSelectionFlags(if (selectedByDefault && !automatic) C.SELECTION_FLAG_DEFAULT else 0)
            .build()
        val positionMs = player.currentPosition
        val playWhenReady = player.playWhenReady
        val updatedConfigurations = if (existing == null) {
            subtitleConfigurations + subtitle
        } else {
            subtitleConfigurations.map { if (it.uri == uri) subtitle else it }
        }
        subtitleConfigurations = updatedConfigurations
        val updated = current.buildUpon()
            .setSubtitleConfigurations(updatedConfigurations)
            .build()
        playbackMediaItem = updated
        if (selectedByDefault) {
            initialTrackSelections += C.TRACK_TYPE_TEXT
            pendingSidecarSelection = subtitle.id
            player.trackSelectionParameters = player.trackSelectionParameters
                .buildUpon()
                .clearOverridesOfType(C.TRACK_TYPE_TEXT)
                .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
                .build()
        }
        player.setMediaSource(sourceBuilder(updated), positionMs)
        player.prepare()
        player.playWhenReady = playWhenReady
        return true
    }

    private fun resizeModeFor(mode: String): Int = when (mode) {
            "fill" -> AspectRatioFrameLayout.RESIZE_MODE_ZOOM
            "original" -> AspectRatioFrameLayout.RESIZE_MODE_FIXED_WIDTH
            "stretch" -> AspectRatioFrameLayout.RESIZE_MODE_FILL
            else -> AspectRatioFrameLayout.RESIZE_MODE_FIT
    }

    fun selectTrack(type: String, groupIndex: Int, trackIndex: Int, trackId: String? = null): Boolean {
        val trackType = when (type) {
            "audio" -> C.TRACK_TYPE_AUDIO
            "subtitle" -> C.TRACK_TYPE_TEXT
            else -> return false
        }
        val player = exoPlayer ?: return false
        val parameters = player.trackSelectionParameters
        val builder = parameters.buildUpon().clearOverridesOfType(trackType)
        if (groupIndex >= 0 && trackIndex >= 0) {
            val selection = if (trackType == C.TRACK_TYPE_TEXT && trackId != null) {
                val matches = player.currentTracks.groups.flatMap { group ->
                    if (group.type != trackType) emptyList()
                    else (0 until group.length).mapNotNull { index ->
                        if (group.isTrackSupported(index) &&
                            group.getTrackFormat(index).id?.substringAfter(':') == trackId) {
                            group to index
                        } else null
                    }
                }
                if (matches.size != 1) return false
                matches.single()
            } else {
                val group = player.currentTracks.groups.getOrNull(groupIndex) ?: return false
                if (group.type != trackType || trackIndex >= group.length ||
                    !group.isTrackSupported(trackIndex)) return false
                group to trackIndex
            }
            builder
                .setTrackTypeDisabled(trackType, false)
                .addOverride(TrackSelectionOverride(selection.first.mediaTrackGroup, selection.second))
        } else {
            if (groupIndex != -1 || trackIndex != -1) return false
            builder.setTrackTypeDisabled(trackType, true)
        }
        if (trackType == C.TRACK_TYPE_TEXT) {
            pendingSidecarSelection = null
            pendingSubtitleRestoreId = null
            pendingSubtitleWarning = null
        }
        initialTrackSelections += trackType
        player.trackSelectionParameters = builder.build()
        emitCurrentTracks()
        return true
    }

    private val initialTrackSelections = mutableSetOf<Int>()

    private fun applyInitialTrackSelection(
        player: ExoPlayer,
        trackType: Int,
        requestedStreamIndex: Int?,
        streams: List<ReportableMediaStream>?,
        initiallyDisabled: Boolean = false,
    ) {
        if (initialTrackSelections.contains(trackType)) return
        if (initiallyDisabled) {
            initialTrackSelections += trackType
            player.trackSelectionParameters = player.trackSelectionParameters
                .buildUpon()
                .clearOverridesOfType(trackType)
                .setTrackTypeDisabled(trackType, true)
                .build()
            return
        }
        val groups = player.currentTracks.groups
            .filter {
                it.type == trackType && it.length > 0 &&
                    (trackType != C.TRACK_TYPE_TEXT || it.isSupported &&
                        player.trackSelectionParameters.overrides[it.mediaTrackGroup]?.trackIndices?.isEmpty() != true)
            }
        if (groups.isEmpty()) return
        if (requestedStreamIndex == null) {
            if (trackType != C.TRACK_TYPE_TEXT) return
            initialTrackSelections += trackType
            if (groups.any { it.isSelected }) return
            player.trackSelectionParameters = player.trackSelectionParameters
                .buildUpon()
                .clearOverridesOfType(trackType)
                .setTrackTypeDisabled(trackType, false)
                .addOverride(TrackSelectionOverride(groups.first().mediaTrackGroup, 0))
                .build()
            return
        }
        val requested = streams?.firstOrNull { it.index == requestedStreamIndex } ?: return
        val match = groups.asSequence()
            .flatMap { group ->
                (0 until group.length).asSequence().map { index ->
                    Triple(group, index, group.getTrackFormat(index))
                }
            }
            .firstOrNull { (_, _, format) ->
                requested.label?.equals(format.label, ignoreCase = true) == true
            }
            ?: groups.asSequence()
                .flatMap { group ->
                    (0 until group.length).asSequence().map { index ->
                        Triple(group, index, group.getTrackFormat(index))
                    }
                }
                .firstOrNull { (_, _, format) ->
                    requested.language?.equals(format.language, ignoreCase = true) == true
                }
            ?: return
        initialTrackSelections += trackType
        val parameters = player.trackSelectionParameters
        player.trackSelectionParameters = parameters.buildUpon()
            .clearOverridesOfType(trackType)
            .setTrackTypeDisabled(trackType, false)
            .addOverride(TrackSelectionOverride(match.first.mediaTrackGroup, match.second))
            .build()
    }

    fun attachView(view: PlayerView, subtitleScale: Float) {
        playerView = view
        view.resizeMode = resizeModeFor(desiredResizeMode)
        libass?.attach(view, subtitleScale.coerceIn(.5f, 2f))
    }

    fun detachView(view: PlayerView) {
        if (playerView === view) {
            libass?.detach()
            playerView = null
        }
    }

    fun release(
        expectedItemId: String? = null,
        expectedSessionId: String? = null,
        keepPreparedSource: Boolean = false,
    ) {
        if (expectedItemId != null && expectedItemId != itemId) return
        if (expectedSessionId != null && expectedSessionId != activeSession?.id) {
            cancelPreload(expectedSessionId)
            return
        }
        val retained = completedPreload?.takeIf { keepPreparedSource && it.session == expectedSessionId }
        if (retained == null) {
            cancelPreload()
        } else {
            // 切集会先 stop 再创建平台视图。若新视图未创建，限时释放已准备的源。
            retryHandler.postDelayed({
                if (completedPreload === retained) cancelPreload()
            }, 30_000L)
        }
        frameExportCancellationListener?.invoke()
        thumbnailSession += 1
        activeSession = null
        volumeGain = null
        cancelNetworkRetry()
        retryTask?.let(retryHandler::removeCallbacks)
        retryTask = null
        resumeRecoveryTask?.let(retryHandler::removeCallbacks)
        resumeRecoveryTask = null
        snapshotTask?.let(snapshotHandler::removeCallbacks)
        snapshotTask = null
        retryAttempts = 0
        dvPath = null
        outputAudio = null
        forcePcm = false
        videoDecoderName = null
        inputBitrate = null
        videoHardware = null
        videoHardwareAvailable = null
        audioDecoderName = null
        droppedVideoFrames = 0L
        val player = exoPlayer
        val shouldClearStreamingCache =
            clearCacheAfterPlayback && player?.playbackState == Player.STATE_ENDED
        appContext?.let { PlaybackService.stop(it, player) }
        libass?.detach()
        playerView?.player = null
        normalization.release()
        player?.release()
        playingSource?.release()
        playingSource = null
        mkvFontCancellation?.set(true)
        mkvFontTask?.cancel(true)
        mkvFontCancellation = null
        mkvFontTask = null
        libass?.release()
        libass = null
        releaseMusicSoundEffects()
        musicIsMusic = false
        exoPlayer = null
        activeStreamingCache = false
        thumbnailCache.evictAll()
        val pendingThumbnails = synchronized(thumbnailRequests) {
            thumbnailRequests.values.flatten().also { thumbnailRequests.clear() }
        }
        pendingThumbnails.forEach { it.success(null) }
        thumbnailUrl = null
        thumbnailHeaders = emptyMap()
        subtitleConfigurations = emptyList()
        failedSubtitleUris.clear()
        pendingSidecarSelection = null
        pendingSubtitleRestoreId = null
        playbackMediaItem = null
        playbackSourceBuilder = null
        embeddedSubtitleOffsetSource = null
        sidecarSubtitleOffsetSources = emptyList()
        audioDelayUs = 0L
        manualSubtitleOffsetUs = 0L
        hlsSubtitleOffsetUs = 0L
        offlineOnly = false
        clearCacheAfterPlayback = false
        val cacheContext = appContext
        if (shouldClearStreamingCache && cacheContext != null &&
            streamingCacheClearPending.compareAndSet(false, true)
        ) {
            streamingCache.invalidateSources()
            scheduleStreamingCacheClear(cacheContext) { error ->
                if (error != null) {
                    Log.w(TAG, "Could not clear streaming cache after playback", error)
                }
            }
        }
        playerView = null
        appContext = null
        itemId = null
        reportContext = null
        subtitleTypeface = null
    }

    override fun onListen(arguments: Any?, eventSink: EventChannel.EventSink?) {
        events = eventSink
        if (musicSoundUnavailable) emitCurrent(mapOf("type" to "musicSoundError"))
        emitCurrent(mapOf("type" to "pip", "active" to pictureInPicture))
        emitPlaybackSnapshot()
        emitCurrentTracks()
    }

    fun emitPictureInPictureState(active: Boolean) {
        pictureInPicture = active
        dvPath?.interpolation?.pip = active
        emitCurrent(mapOf("type" to "pip", "active" to active))
    }

    override fun onCancel(arguments: Any?) {
        events = null
    }

    private fun emitPlaybackSnapshot() {
        val player = exoPlayer ?: return
        val session = activeSession ?: return
        emitPlaybackSnapshot(player, session)
    }

    private fun emitCurrentTracks() {
        val player = exoPlayer ?: return
        val session = activeSession ?: return
        emitTracks(player, session, player.currentTracks)
    }

    private fun startPlaybackSnapshots(player: ExoPlayer, session: PlayerSession) {
        val task = object : Runnable {
            override fun run() {
                if (!isCurrentSession(player, session)) {
                    if (snapshotTask === this) snapshotTask = null
                    return
                }
                emitPlaybackSnapshot(player, session)
                snapshotHandler.postDelayed(this, PLAYBACK_SNAPSHOT_INTERVAL_MS)
            }
        }
        snapshotTask = task
        snapshotHandler.post(task)
    }

    private fun hasDefaultNetwork(context: Context): Boolean {
        val manager = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        return manager.activeNetwork != null
    }

    private fun waitForNetworkRetry(
        context: Context,
        player: ExoPlayer,
        session: PlayerSession,
    ) {
        cancelNetworkRetry()
        val manager = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                if (networkRetryCallback !== this || !isCurrentSession(player, session)) return
                cancelNetworkRetry()
                scheduleRetry(player, session, delayMs = 0)
            }
        }
        networkRetryManager = manager
        networkRetryCallback = callback
        manager.registerDefaultNetworkCallback(callback, retryHandler)
        // 局域网服务器不要求公网验证；未收到网络恢复通知时仍按原有次数重试。
        scheduleRetry(player, session, delayMs = NETWORK_WAIT_TIMEOUT_MS)
    }

    private fun cancelNetworkRetry() {
        val manager = networkRetryManager
        val callback = networkRetryCallback
        networkRetryManager = null
        networkRetryCallback = null
        if (manager != null && callback != null) {
            runCatching { manager.unregisterNetworkCallback(callback) }
        }
    }

    private fun scheduleRetry(
        player: ExoPlayer,
        session: PlayerSession,
        delayMs: Long = RETRY_DELAY_MS,
    ) {
        retryTask?.let(retryHandler::removeCallbacks)
        val task = object : Runnable {
            override fun run() {
                if (!isCurrentSession(player, session) || retryTask !== this) return
                retryTask = null
                cancelNetworkRetry()
                player.prepare()
            }
        }
        retryTask = task
        retryHandler.postDelayed(task, delayMs)
    }

    private fun emitPlaybackSnapshot(player: ExoPlayer, session: PlayerSession) {
        val duration = player.duration.takeIf { it != C.TIME_UNSET }?.coerceAtLeast(0) ?: 0
        val videoFormat = player.videoFormat
        val audioFormat = player.audioFormat
        val counters = player.videoDecoderCounters?.also { it.ensureUpdated() }
        emit(
            player,
            session,
            mapOf(
                "type" to "snapshot",
                "positionMs" to player.currentPosition,
                "durationMs" to duration,
                "bufferedPositionMs" to player.bufferedPosition,
                "canSeek" to canSeek(player),
                "isPlaying" to player.isPlaying,
                "isBuffering" to (player.playbackState == Player.STATE_BUFFERING),
                "videoCodec" to codecLabel(videoFormat),
                "audioCodec" to codecLabel(audioFormat),
                "videoWidth" to videoFormat?.width?.takeIf { it > 0 },
                "videoHeight" to videoFormat?.height?.takeIf { it > 0 },
                "videoBitrate" to videoFormat?.bitrate?.takeIf { it > 0 },
                "videoHdrFormat" to (dvPath?.dynamicHdr ?: hdrFormatLabel(videoFormat)),
                "interpolation" to dvPath?.interpolation?.status,
                "interpolationActive" to (dvPath?.interpolation?.active() == true),
                "interpolatedFrames" to dvPath?.interpolation?.rendered,
                "renderPath" to listOfNotNull(
                    if (player.isTunnelingEnabled) "Tunneling" else null,
                    dvPath?.vividStatus,
                    if (videoDecoderName?.startsWith("ffmpeg-") == true) "FFmpeg / RGBA" else null,
                    if (videoFormat?.sampleMimeType == MimeTypes.VIDEO_DOLBY_VISION)
                        "DV / frames=${counters?.renderedOutputBufferCount ?: 0}" else null,
                ).joinToString(" / ").ifBlank { null },
                "dvProfile" to videoFormat?.codecs?.split(',')?.firstNotNullOfOrNull { codec ->
                    Regex("""(?:dvhe|dvh1|dva1|dvav|dav1)\.(\d{2})\.\d{2}""")
                        .matchEntire(codec.trim().lowercase(Locale.ROOT))?.groupValues?.get(1)?.toIntOrNull()
                },
                "videoColorSpace" to colorSpaceLabel(videoFormat),
                "videoColorRange" to colorRangeLabel(videoFormat),
                "videoColorTransfer" to colorTransferLabel(videoFormat),
                "assCorrectionUs" to libass?.correctionUs,
                "normalization" to normalization.describe,
                "videoFrameRate" to videoFormat?.frameRate?.takeIf { it > 0f }?.toDouble(),
                "videoDecoder" to videoDecoderName,
                "audioOutput" to outputAudio,
                "dvPath" to dvPath?.let { path ->
                    if (path.synthesisStatus != null) return@let path.synthesisStatus
                    val track = path.conversion(videoFormat) ?: return@let null
                    val output = when {
                        path.mode == DvConversionMode.DV81 -> "P8.1 RPU=${track.convertedRpuCount}"
                        track.hdr10Base -> "HDR10 BL"
                        else -> "HEVC BL"
                    }
                    listOfNotNull("P7 -> $output", path.fallbackReason).joinToString(" / ")
                },
                "audioDecoder" to audioDecoderName,
                "inputBitrate" to inputBitrate,
                "videoHardware" to videoHardware,
                "videoHardwareAvailable" to videoHardwareAvailable,
                "videoBitDepth" to videoFormat?.colorInfo?.lumaBitdepth?.takeIf { it > 0 },
                "renderedFrames" to counters?.renderedOutputBufferCount,
                "droppedFrames" to (counters?.droppedBufferCount?.toLong() ?: droppedVideoFrames),
                "audioSampleRate" to audioFormat?.sampleRate?.takeIf { it > 0 },
                "audioChannels" to audioFormat?.channelCount?.takeIf { it > 0 },
                "audioBitrate" to audioFormat?.bitrate?.takeIf { it > 0 },
            ),
        )
    }

    private fun codecLabel(format: Format?): String? {
        if (format?.sampleMimeType == MimeTypes.AUDIO_E_AC3_JOC) return "E-AC-3 JOC / Atmos"
        if (format?.sampleMimeType == MimeTypes.AUDIO_TRUEHD) return "Dolby TrueHD"
        val values = listOfNotNull(
            format?.codecs?.takeIf { it.isNotBlank() },
            format?.sampleMimeType?.takeIf { it.isNotBlank() },
        )
        return values.joinToString(" / ").takeIf { it.isNotEmpty() }
    }

    private fun hdrFormatLabel(format: Format?): String? {
        if (format == null) return null
        if (format.sampleMimeType == MimeTypes.VIDEO_DOLBY_VISION ||
            MimeTypes.isDolbyVisionCodec(format.codecs, null)
        ) {
            return "Dolby Vision"
        }
        val colorInfo = format.colorInfo ?: return null
        return when (colorInfo.colorTransfer) {
            C.COLOR_TRANSFER_ST2084 -> "PQ"
            C.COLOR_TRANSFER_HLG -> "HLG"
            C.COLOR_TRANSFER_SDR -> "SDR"
            else -> null
        }
    }

    private fun colorSpaceLabel(format: Format?): String? {
        return when (format?.colorInfo?.colorSpace) {
            C.COLOR_SPACE_BT601 -> "BT.601"
            C.COLOR_SPACE_BT709 -> "BT.709"
            C.COLOR_SPACE_BT2020 -> "BT.2020"
            else -> null
        }
    }

    private fun colorRangeLabel(format: Format?): String? {
        return when (format?.colorInfo?.colorRange) {
            C.COLOR_RANGE_FULL -> "Full"
            C.COLOR_RANGE_LIMITED -> "Limited"
            else -> null
        }
    }

    private fun colorTransferLabel(format: Format?): String? {
        return when (format?.colorInfo?.colorTransfer) {
            C.COLOR_TRANSFER_SDR -> "SDR"
            C.COLOR_TRANSFER_ST2084 -> "PQ"
            C.COLOR_TRANSFER_HLG -> "HLG"
            else -> null
        }
    }

    private fun emitPlaybackInfo(player: ExoPlayer, session: PlayerSession) {
        val duration = player.duration.takeIf { it != C.TIME_UNSET }?.coerceAtLeast(0) ?: 0
        emit(
            player,
            session,
            mapOf(
                "type" to "playbackInfo",
                "durationMs" to duration,
                "positionMs" to player.currentPosition,
                "canSeek" to canSeek(player),
            ),
        )
    }

    private fun emitState(player: ExoPlayer, session: PlayerSession, state: Int) {
        val value = when (state) {
            Player.STATE_READY -> "ready"
            Player.STATE_ENDED -> "completed"
            Player.STATE_BUFFERING -> "buffering"
            else -> "idle"
        }
        emit(player, session, mapOf("type" to "state", "value" to value))
    }

    private fun canSeek(player: ExoPlayer): Boolean {
        if (player.isCurrentMediaItemSeekable) return true
        val duration = player.duration
        return duration != C.TIME_UNSET && duration > 0 && !player.isCurrentMediaItemDynamic
    }

    private fun emitTracks(player: ExoPlayer, session: PlayerSession, tracks: Tracks) {
        val audio = mutableListOf<Map<String, Any?>>()
        val subtitles = mutableListOf<Map<String, Any?>>()
        tracks.groups.forEachIndexed { groupIndex, group ->
            val destination = when (group.type) {
                C.TRACK_TYPE_AUDIO -> audio
                C.TRACK_TYPE_TEXT -> subtitles
                else -> return@forEachIndexed
            }
            for (trackIndex in 0 until group.length) {
                val format = group.getTrackFormat(trackIndex)
                destination += mapOf(
                    "groupIndex" to groupIndex,
                    "trackIndex" to trackIndex,
                    "id" to format.id?.substringAfter(':'),
                    "label" to (format.label ?: format.language ?: "轨道 ${trackIndex + 1}"),
                    "language" to format.language,
                    "selected" to group.isTrackSelected(trackIndex),
                )
            }
        }
        emit(
            player,
            session,
            mapOf("type" to "tracks", "audio" to audio, "subtitles" to subtitles),
        )
    }

    private fun emitCurrent(event: Map<String, Any?>) {
        val player = exoPlayer ?: return
        val session = activeSession ?: return
        emit(player, session, event)
    }

    private fun emit(player: ExoPlayer, session: PlayerSession, event: Map<String, Any?>) {
        if (!isCurrentSession(player, session)) return
        events?.success(event + ("sessionId" to session.id))
    }

    private fun isCurrentSession(player: ExoPlayer, session: PlayerSession): Boolean =
        exoPlayer === player && activeSession == session

    private data class PlayerSession(
        val id: String,
        val generation: Long,
        val startedAtElapsedMs: Long = SystemClock.elapsedRealtime(),
    )

    private fun classifyError(error: PlaybackException): PlayerError {
        val certificateFailure = generateSequence<Throwable>(error) { it.cause }.take(8).any {
            it is java.security.cert.CertificateException ||
                it is java.security.cert.CertPathValidatorException ||
                it is javax.net.ssl.SSLPeerUnverifiedException
        }
        if (certificateFailure) {
            return PlayerError("security", "tls", "服务器证书验证失败，请检查服务器配置。", false)
        }
        if (hasSubtitleCause(error)) {
            return PlayerError(
                "subtitle",
                "subtitle",
                "字幕加载失败，请关闭当前字幕或选择其他字幕。",
                false,
            )
        }
        val responseCode = findHttpResponseCode(error)
        val sourceStage = if (reportContext?.playMethod == "Transcode") {
            "server-transcode"
        } else {
            "source-open"
        }
        return when (responseCode) {
            401 -> PlayerError("authentication", "source-open", "播放被服务器拒绝：登录凭据已失效，请重新登录。", false)
            403 -> PlayerError("forbidden", "source-open", "播放被服务器拒绝：当前账户没有此媒体的访问权限。", false)
            404, 410 -> PlayerError("stream_expired", sourceStage, "播放地址已失效，正在重新协商。", false)
            429 -> PlayerError("server_busy", sourceStage, "服务器请求过于频繁。", false)
            in 500..599 -> if (reportContext?.playMethod == "Transcode") {
                PlayerError("transcode", "server-transcode", "服务器转码失败，请调整字幕或播放质量后重试。", true)
            } else {
                PlayerError("server_unavailable", "source-open", "服务器暂时不可用。", true)
            }
            else -> when {
                hasNetworkCause(error) -> PlayerError("network", sourceStage, "网络连接中断，无法继续播放。", true)
                error.errorCode == PlaybackException.ERROR_CODE_DECODING_RESOURCES_RECLAIMED ->
                    PlayerError("decoder_resources_reclaimed", "decoder", "系统回收了解码资源，请稍后重试。", false)
                error.errorCode == PlaybackException.ERROR_CODE_DECODER_QUERY_FAILED ->
                    PlayerError("decoder", "decoder", "设备无法查询解码器，请尝试切换播放内核或重试。", false)
                error.errorCode == PlaybackException.ERROR_CODE_DECODER_INIT_FAILED ||
                    error.errorCode == PlaybackException.ERROR_CODE_DECODING_FAILED ||
                    error.errorCode == PlaybackException.ERROR_CODE_DECODING_FORMAT_EXCEEDS_CAPABILITIES ||
                    error.errorCode == PlaybackException.ERROR_CODE_DECODING_FORMAT_UNSUPPORTED ||
                    hasDecoderCause(error) ->
                    PlayerError("decoder", "decoder", "设备无法解码当前音视频，请尝试切换播放内核或较低的播放质量。", false)
                else -> PlayerError("unknown", sourceStage, "播放失败，请重试。", false)
            }
        }
    }

    private fun hasDecoderCause(error: Throwable): Boolean {
        var cause: Throwable? = error
        while (cause != null) {
            val className = cause.javaClass.simpleName.lowercase()
            val message = cause.message?.lowercase().orEmpty()
            if (
                className.contains("decoder") ||
                className.contains("mediacodec") ||
                message.contains("decoder") ||
                message.contains("mediacodec") ||
                message.contains("codec") &&
                    (message.contains("unsupported") ||
                        message.contains("init") ||
                        message.contains("decode"))
            ) return true
            cause = cause.cause
        }
        return false
    }

    private fun hasSubtitleCause(error: Throwable): Boolean {
        if (error is ExoPlaybackException && error.type == ExoPlaybackException.TYPE_RENDERER) {
            if (MimeTypes.getTrackType(error.rendererFormat?.sampleMimeType) == C.TRACK_TYPE_TEXT ||
                error.rendererName == "TextRenderer" || error.rendererName == "AssRenderer"
            ) return true
        }
        var cause: Throwable? = error
        while (cause != null) {
            if (cause is SidecarSubtitleException) return true
            cause = cause.cause
        }
        return false
    }

    private fun recoverFromDecoderFailure(
        context: Context,
        player: ExoPlayer,
        session: PlayerSession,
        error: PlaybackException,
        excludedDecoders: MutableSet<String>,
    ): Boolean {
        if (decoderRetryAttempts >= MAX_DECODER_RETRIES) return false
        when (error.errorCode) {
            PlaybackException.ERROR_CODE_DECODING_RESOURCES_RECLAIMED -> {
                if (retriedReclaimedDecoder) return false
                retriedReclaimedDecoder = true
            }
            PlaybackException.ERROR_CODE_DECODING_FAILED -> {
                val rendererError = error as? ExoPlaybackException ?: return false
                if (rendererError.type != ExoPlaybackException.TYPE_RENDERER) return false
                val format = rendererError.rendererFormat ?: return false
                val failedCodec =
                    (rendererError.rendererException as? MediaCodecDecoderException)?.codecInfo
                        ?: return false
                val hasAlternative = runCatching {
                    MediaCodecSelector.DEFAULT.getDecoderInfos(failedCodec.mimeType, failedCodec.secure, false)
                        .any { candidate ->
                            candidate.name != failedCodec.name && candidate.name !in excludedDecoders &&
                                candidate.isFormatSupported(context, format)
                        }
                }.getOrDefault(false)
                if (!hasAlternative || !excludedDecoders.add(failedCodec.name)) return false
            }
            else -> return false
        }

        decoderRetryAttempts += 1
        emit(
            player,
            session,
            mapOf(
                "type" to "retrying",
                "attempt" to decoderRetryAttempts,
                "category" to "decoder",
                "stage" to "decoder",
                "delayMs" to RETRY_DELAY_MS,
            ),
        )
        // prepare() 沿用同一播放器的媒体、位置、轨道选择和 playWhenReady。
        scheduleRetry(player, session)
        return true
    }

    // 合并源可能在首次返回轨道之前失败，等重建后的轨道可用再决定是否提示。
    private fun finishSubtitleRecovery(player: ExoPlayer, session: PlayerSession) {
        val warning = pendingSubtitleWarning ?: return
        pendingSubtitleWarning = null
        val parameters = player.trackSelectionParameters
        if (C.TRACK_TYPE_TEXT in parameters.disabledTrackTypes) return
        val groups = player.currentTracks.groups.filter { group ->
            group.type == C.TRACK_TYPE_TEXT &&
                parameters.overrides[group.mediaTrackGroup]?.trackIndices?.isEmpty() != true
        }
        // 重建后仍有有效选择时，保留正在显示的字幕。
        if (groups.any { it.isSelected && it.isSupported }) return
        for (group in groups) {
            for (index in 0 until group.length) {
                if (!group.isTrackSupported(index) ||
                    group.getTrackFormat(index).id?.substringAfter(':')?.startsWith("sidecar-") == true
                ) continue
                initialTrackSelections += C.TRACK_TYPE_TEXT
                player.trackSelectionParameters = parameters.buildUpon()
                    .clearOverridesOfType(C.TRACK_TYPE_TEXT)
                    .addOverride(TrackSelectionOverride(group.mediaTrackGroup, index))
                    .build()
                Log.i(TAG, "subtitle_recovery embedded session=${session.id}")
                return
            }
        }
        emit(player, session, mapOf("type" to "subtitleError", "message" to warning))
    }

    private fun recoverFromSubtitleFailure(
        player: ExoPlayer,
        session: PlayerSession,
        error: PlaybackException,
    ): Boolean {
        var cause: Throwable? = error
        var failedUri: Uri? = null
        while (cause != null) {
            if (cause is SidecarSubtitleException) {
                failedUri = cause.subtitleUri
                break
            }
            cause = cause.cause
        }
        val rendererId = (error as? ExoPlaybackException)?.rendererFormat?.id?.substringAfter(':')
        if (failedUri == null && rendererId != null) {
            failedUri = subtitleConfigurations.firstOrNull { it.id == rendererId }?.uri
        }
        Log.w(TAG, "subtitle_recovery sidecar=${failedUri != null} " +
            "httpStatus=${findHttpResponseCode(error)} causes=${causeTypes(error)}")
        val position = player.currentPosition
        val playWhenReady = player.playWhenReady
        if (failedUri != null) {
            val item = playbackMediaItem ?: return false
            val sourceBuilder = playbackSourceBuilder ?: return false
            if (!failedSubtitleUris.add(failedUri)) return false
            val selectedId = pendingSidecarSelection ?: player.currentTracks.groups
                .firstOrNull { it.type == C.TRACK_TYPE_TEXT && it.isSelected }
                ?.let { group ->
                    (0 until group.length).firstOrNull { group.isTrackSelected(it) }
                        ?.let { group.getTrackFormat(it).id?.substringAfter(':') }
                }
            pendingSidecarSelection = subtitleConfigurations
                .firstOrNull { it.id == selectedId && it.uri !in failedSubtitleUris }?.id
            // 加载/解析失败的外挂源必须移出合并源；只禁用文字渲染不能解除准备阶段的错误。
            player.setMediaSource(sourceBuilder(item), position)
        } else {
            val failedFormat = (error as? ExoPlaybackException)?.rendererFormat ?: return false
            val group = player.currentTracks.groups.firstOrNull { group ->
                group.type == C.TRACK_TYPE_TEXT && (0 until group.length).any {
                    group.getTrackFormat(it) == failedFormat
                }
            } ?: return false
            val parameters = player.trackSelectionParameters
            if (parameters.overrides[group.mediaTrackGroup]?.trackIndices?.isEmpty() == true) return false
            // 空 override 只排除故障字幕组，保留用户后来选择的其他字幕和字幕开关。
            player.trackSelectionParameters = parameters.buildUpon()
                .addOverride(TrackSelectionOverride(group.mediaTrackGroup, emptyList()))
                .build()
        }
        val message = if (isOversizedAssFailure(error)) {
            "当前 ASS 字幕超过 EXO 的解析上限，已停用该字幕；可选择其他字幕或切换至 MPV。"
        } else {
            "EXO 字幕加载失败，已停用出错字幕；可重新选择或加载字幕。"
        }
        if (failedUri != null) pendingSubtitleWarning = message
        player.prepare()
        if (position > 0) player.seekTo(position)
        player.playWhenReady = playWhenReady
        if (failedUri == null) {
            emit(player, session, mapOf("type" to "subtitleError", "message" to message))
        }
        return true
    }

    private fun isOversizedAssFailure(error: Throwable): Boolean {
        var cause: Throwable? = error
        while (cause != null) {
            if (cause is SubtitleTooLargeException) return true
            cause = cause.cause
        }
        return false
    }

    private fun findHttpResponseCode(error: Throwable): Int? {
        var cause: Throwable? = error
        while (cause != null) {
            if (cause is HttpDataSource.InvalidResponseCodeException) return cause.responseCode
            cause = cause.cause
        }
        return null
    }

    private fun hasNetworkCause(error: Throwable): Boolean {
        var cause: Throwable? = error
        while (cause != null) {
            if (cause is UnknownHostException || cause is SocketException || cause is InterruptedIOException) return true
            val errorCode = when (cause) {
                is DataSourceException -> cause.reason
                is PlaybackException -> cause.errorCode
                else -> null
            }
            if (errorCode == PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED ||
                errorCode == PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT
            ) return true
            cause = cause.cause
        }
        return false
    }

    private fun diagnosticLoadErrorType(error: Throwable): String {
        val chain = generateSequence<Throwable>(error) { it.cause }.take(12).toList().asReversed()
        for (cause in chain) {
            when (cause) {
                is java.net.SocketTimeoutException -> return "SocketTimeoutException"
                is java.net.ConnectException -> return "ConnectException"
                is UnknownHostException -> return "UnknownHostException"
                is javax.net.ssl.SSLHandshakeException -> return "SSLHandshakeException"
                is javax.net.ssl.SSLException -> return "SSLException"
                is java.io.EOFException -> return "EOFException"
                is SocketException -> return "SocketException"
                is InterruptedIOException -> return "InterruptedIOException"
                is HttpDataSource.InvalidResponseCodeException -> return "InvalidResponseCodeException"
                is HttpDataSource.InvalidContentTypeException -> return "InvalidContentTypeException"
                is HttpDataSource.CleartextNotPermittedException -> return "CleartextNotPermittedException"
                is HttpDataSource.HttpDataSourceException -> return "HttpDataSourceException"
                is androidx.media3.datasource.cache.Cache.CacheException -> return "CacheException"
                is androidx.media3.exoplayer.source.UnrecognizedInputFormatException -> return "UnrecognizedInputFormatException"
                is androidx.media3.common.ParserException -> return "ParserException"
                is IOException -> return "IOException"
            }
        }
        val simpleName = chain.firstOrNull()?.javaClass?.simpleName.orEmpty()
        return if (simpleName.length > 2) simpleName else "UnknownIOException"
    }

    private fun causeTypes(error: Throwable): String {
        val parts = mutableListOf<String>()
        var cause: Throwable? = error
        while (cause != null && parts.size < 8) {
            parts += cause::class.java.name
            cause = cause.cause
        }
        return parts.joinToString(" <- ")
    }

    private fun playbackStateName(state: Int): String = when (state) {
        Player.STATE_IDLE -> "IDLE"
        Player.STATE_BUFFERING -> "BUFFERING"
        Player.STATE_READY -> "READY"
        Player.STATE_ENDED -> "ENDED"
        else -> state.toString()
    }

    private fun subtitleMimeType(codec: String): String? = when (codec.lowercase()) {
        "srt", "subrip" -> "application/x-subrip"
        "vtt", "webvtt" -> "text/vtt"
        "ass", "ssa" -> "text/x-ssa"
        "ttml", "dfxp" -> "application/ttml+xml"
        "pgs", "sup", "pgssub", "hdmv_pgs_subtitle" -> "application/pgs"
        else -> null
    }

    private fun subtitleMimeTypeForUrl(url: String): String? {
        val path = runCatching { android.net.Uri.parse(url).path.orEmpty() }
            .getOrDefault("")
        return subtitleMimeType(path.substringAfterLast('.', ""))
    }

    private fun isRemoteMkv(url: String, mimeType: String?): Boolean {
        val scheme = Uri.parse(url).scheme?.lowercase()
        if (scheme != "http" && scheme != "https") return false
        val mime = mimeType?.lowercase().orEmpty()
        return mime.contains("matroska") || mime.contains("mkv") ||
            Uri.parse(url).path.orEmpty().endsWith(".mkv", ignoreCase = true)
    }

    private fun isHlsSource(url: String, mimeType: String?): Boolean {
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

    private fun isDashSource(url: String, mimeType: String?): Boolean {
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

    private data class PlayerError(
        val category: String,
        val stage: String,
        val message: String,
        val retryable: Boolean,
    )

    companion object {
        private val instance = Media3Player()

        fun shared(): Media3Player = instance

        private const val MAX_NETWORK_RETRIES = 2
        private const val MAX_DECODER_RETRIES = 2
        private const val MAX_BACK_BUFFER_MS = 30_000
        private const val RETRY_DELAY_MS = 1_500L
        private const val NETWORK_WAIT_TIMEOUT_MS = 30_000L
        private const val PLAYBACK_SNAPSHOT_INTERVAL_MS = 500L
        private const val RESUME_RECOVERY_DELAY_MS = 3_000L
        private const val RESUME_RECOVERY_MIN_BUFFER_MS = 10_000L
        private const val TAG = "CoveMedia3"
    }
}
