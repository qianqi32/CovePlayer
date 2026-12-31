package com.coveplayer.app

import android.content.Context
import android.os.Handler
import androidx.media3.common.MediaItem
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSource
import androidx.media3.exoplayer.PlaybackLooperProvider
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.exoplayer.hls.HlsMediaSource
import androidx.media3.exoplayer.hls.DefaultHlsExtractorFactory
import androidx.media3.exoplayer.source.preload.DefaultPreloadManager
import androidx.media3.exoplayer.source.preload.PreloadException
import androidx.media3.exoplayer.source.preload.PreloadManagerListener


// 选轨与正式播放共用 playback looper，预载时的解析器随媒体源一起移交。
@UnstableApi
internal class NextMediaSource(
    private val context: Context,
    val session: String,
    val attempt: Long?,
    private val url: String,
    private val positionMs: Long,
    private val policy: NativeSubtitlePlaybackPolicy,
    private val useAss: Boolean,
    private val mime: String?,
    private val headers: Map<String, String>,
    private val ignoreInvalidCertificates: Boolean,
    private val route: CoveMediaProxyRoute,
) {
    val dvPath = DvPlaybackPath(context)
    val loopers = PlaybackLooperProvider()
    private val playbackHandler = Handler(loopers.obtainLooper())
    private val item = MediaItem.Builder().setUri(url).setMimeType(mime).build()
    private var manager: DefaultPreloadManager? = null
    private var preparedAss: Media3Libass? = null
    private var ready = false
    private var failed = false
    private var released = false
    @Volatile private var hlsOffset: Long? = null
    @Volatile private var onOffset: ((Long) -> Unit)? = null

    fun prepare(data: DataSource.Factory, hls: Boolean, manifest: DataSource.Factory) {
        val manager = DefaultPreloadManager.Builder(context) {
            if (positionMs == 0L) DefaultPreloadManager.PreloadStatus.PRELOAD_STATUS_TRACKS_SELECTED
            else DefaultPreloadManager.PreloadStatus.specifiedRangeLoaded(positionMs, 500L)
        }.setPreloadLooper(playbackHandler.looper).build()
        this.manager = manager
        val ass = if (useAss) Media3Libass(context, policy) else null
        preparedAss = ass
        val parser = ass?.subtitleParserFactory ?: CoveSubtitleParserFactory
        val source = if (hls) {
            HlsMediaSource.Factory(androidx.media3.exoplayer.hls.HlsDataSourceFactory { type ->
                if (type == androidx.media3.common.C.DATA_TYPE_MEDIA || type == androidx.media3.common.C.DATA_TYPE_MEDIA_INITIALIZATION)
                    data.createDataSource() else manifest.createDataSource()
            }).setSubtitleParserFactory(parser)
                .setExtractorFactory(HlsTimestampObserver(DefaultHlsExtractorFactory()) { offset ->
                    hlsOffset = offset
                    onOffset?.invoke(offset)
                }).createMediaSource(item)
        } else {
            DefaultMediaSourceFactory(data, playbackExtractors(dvPath, parser, ass))
                .setSubtitleParserFactory(parser).createMediaSource(item)
        }
        manager.addListener(object : PreloadManagerListener {
            override fun onCompleted(mediaItem: MediaItem) {
                ready = true
            }

            override fun onError(error: PreloadException) {
                failed = true
                if (!taken) release()
            }
        })
        manager.add(source, 0)
        manager.invalidate()
    }

    private var taken = false

    fun mismatch(
        currentUrl: String,
        startMs: Long,
        currentPolicy: NativeSubtitlePlaybackPolicy,
        libassEnabled: Boolean,
        currentMime: String?,
        currentHeaders: Map<String, String>,
        ignoreInvalid: Boolean,
        currentRoute: CoveMediaProxyRoute,
    ): String? = when {
        failed -> "source_prepare_failed"
        currentUrl != url || positionMs != startMs -> "url_or_position_changed"
        currentPolicy != policy || libassEnabled != useAss -> "subtitle_policy_changed"
        !ready -> "source_not_ready"
        currentMime != mime || headers != currentHeaders || ignoreInvalid != ignoreInvalidCertificates ||
            !route.sameConfiguration(currentRoute) -> "request_changed"
        else -> null
    }

    fun take(offset: (Long) -> Unit): MediaSource? {
        val source = manager?.getMediaSource(item) ?: return null
        taken = true
        onOffset = offset
        hlsOffset?.let(offset)
        return source
    }

    fun transferAss() = preparedAss.also { preparedAss = null }

    fun release() {
        if (released) return
        released = true
        onOffset = null
        runCatching { manager?.release() }
        val unused = preparedAss
        preparedAss = null
        playbackHandler.post {
            if (unused != null) Handler(android.os.Looper.getMainLooper()).post { unused.release() }
            loopers.releaseLooper()
        }
    }
}
