package com.coveplayer.app

import android.content.Context
import android.os.Handler
import androidx.media3.common.MediaItem
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSource
import androidx.media3.exoplayer.PlaybackLooperProvider
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.exoplayer.source.preload.DefaultPreloadManager
import androidx.media3.exoplayer.source.preload.PreloadException
import androidx.media3.exoplayer.source.preload.PreloadManagerListener
import androidx.media3.extractor.DefaultExtractorsFactory
import androidx.media3.extractor.ExtractorsFactory
import androidx.media3.extractor.text.SubtitleParser

// 文件头由有字节上限的缓存任务写入。只准备时间线，正式协商后才绑定数据源与字幕解析器。
@UnstableApi
internal class NextMediaSource(
    context: Context,
    val session: String,
    val attempt: Long?,
    url: String,
    private val mime: String?,
    private val headers: Map<String, String>,
    private val ignoreInvalidCertificates: Boolean,
    private val route: CoveMediaProxyRoute,
) {
    val loopers = PlaybackLooperProvider()
    private val playbackHandler = Handler(loopers.obtainLooper())
    private val item = MediaItem.Builder().setUri(url).setMimeType(mime).build()
    private val manager = DefaultPreloadManager.Builder(context.applicationContext) {
        DefaultPreloadManager.PreloadStatus.PRELOAD_STATUS_SOURCE_PREPARED
    }.setPreloadLooper(playbackHandler.looper).build()
    private lateinit var data: DataSource.Factory
    private lateinit var extractors: ExtractorsFactory
    private var ready = false
    private var failed = false

    fun prepare() {
        val source = ProgressiveMediaSource.Factory(
            DataSource.Factory { data.createDataSource() },
            ExtractorsFactory { extractors.createExtractors() },
        ).createMediaSource(item)
        manager.addListener(object : PreloadManagerListener {
            override fun onCompleted(mediaItem: MediaItem) {
                ready = true
            }

            override fun onError(error: PreloadException) {
                failed = true
            }
        })
        manager.add(source, 0)
        manager.invalidate()
    }

    fun mismatch(
        currentMime: String?,
        currentHeaders: Map<String, String>,
        ignoreInvalid: Boolean,
        currentRoute: CoveMediaProxyRoute,
    ): String? = when {
        failed -> "source_prepare_failed"
        !ready -> "source_not_ready"
        currentMime != mime || headers != currentHeaders || ignoreInvalid != ignoreInvalidCertificates ||
            !route.sameConfiguration(currentRoute) -> "request_changed"
        else -> null
    }

    fun take(
        factory: DataSource.Factory,
        parser: SubtitleParser.Factory,
        ass: Media3Libass?,
    ): MediaSource? {
        data = factory
        extractors = ass?.extractorsFactory() ?: DefaultExtractorsFactory().setSubtitleParserFactory(parser)
        return manager.getMediaSource(item)
    }

    fun release() {
        manager.release()
        playbackHandler.post { loopers.releaseLooper() }
    }
}
