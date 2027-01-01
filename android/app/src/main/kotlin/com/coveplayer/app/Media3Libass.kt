package com.coveplayer.app

import android.content.Context
import android.util.Log
import android.graphics.SurfaceTexture
import android.view.TextureView
import java.util.concurrent.atomic.AtomicLong
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.Tracks
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.RenderersFactory
import androidx.media3.extractor.ExtractorsFactory
import androidx.media3.extractor.mkv.MatroskaExtractor
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.ui.PlayerView
import io.github.peerless2012.ass.media.AssHandler
import androidx.media3.extractor.mp4.Mp4Extractor
import androidx.media3.extractor.mp4.FragmentedMp4Extractor
import io.github.peerless2012.ass.media.factory.AssRenderersFactory
import io.github.peerless2012.ass.media.parser.AssSubtitleParserFactory
import io.github.peerless2012.ass.media.type.AssRenderType
import io.github.peerless2012.ass.media.widget.AssSubtitleTextureView
import java.io.File

@UnstableApi
internal class Media3Libass(
    private val context: Context,
    private val policy: NativeSubtitlePlaybackPolicy,
) {
    private val handler = AssHandler(AssRenderType.OVERLAY_OPEN_GL)
    private val assParserFactory = AssSubtitleParserFactory(handler)
    private var overlay: AssSubtitleTextureView? = null
    private var customFontPath = policy.customFontPath
    private var selectedSidecar = false
    private var manualOffsetUs = 0L
    private var hlsOffsetUs = 0L

    @Volatile
    private var renderOffsetUs = 0L
    @Volatile var correctionUs = 0L
        private set
    @Volatile private var videoTargetNs = 0L
    @Volatile private var videoPtsUs = 0L

    @Volatile
    private var fontScale = 1f

    val subtitleParserFactory: SubtitleParser.Factory = object : SubtitleParser.Factory {
        override fun supportsFormat(format: Format): Boolean =
            CoveSubtitleParserFactory.supportsFormat(format)

        override fun getCueReplacementBehavior(format: Format): Int =
            CoveSubtitleParserFactory.getCueReplacementBehavior(format)

        override fun create(format: Format): SubtitleParser {
            if (format.sampleMimeType != MimeTypes.TEXT_SSA &&
                format.sampleMimeType != "text/x-ass"
            ) {
                return CoveSubtitleParserFactory.create(format)
            }
            if (!handler.hasTracks()) {
                addFontFromAsset(policy.fallbackFontAsset)
                customFontPath?.let(::addFontFromFile)
            }
            val assFormat = if (format.sampleMimeType == MimeTypes.TEXT_SSA) format else {
                format.buildUpon().setSampleMimeType(MimeTypes.TEXT_SSA).build()
            }
            return assParserFactory.create(assFormat)
        }
    }

    fun mkvExtractor() = ZlibMatroskaExtractor(subtitleParserFactory, handler, flags = 0)

    fun renderersFactory(delegate: RenderersFactory): RenderersFactory =
        AssRenderersFactory(handler, delegate)

    fun init(player: ExoPlayer) {
        handler.renderCallback = { it?.setFontScale(fontScale) }
        handler.init(player)
        player.setVideoFrameMetadataListener { pts, releaseNs, _, _ ->
            videoPtsUs = pts
            videoTargetNs = releaseNs
        }
    }

    fun attach(view: PlayerView, scale: Float) {
        detach()
        setFontScale(scale)
        val subtitleView = view.subtitleView ?: return
        val texture = AssSubtitleTextureView(view.context, handler)
        subtitleView.addView(
            texture,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            ),
        )
        overlay = texture
        // TextureView 更新回调反映字幕合成时间。只采集能与视频帧配对的样本，
        // 以中位数抵消偶发调度延迟，避免将拖动和暂停计入偏移。
        val target = AtomicLong()
        val samples = mutableListOf<Long>()
        correctionUs = 0L
        texture.surfaceTextureListener = object : TextureView.SurfaceTextureListener by texture {
            override fun onSurfaceTextureUpdated(surface: SurfaceTexture) {
                texture.onSurfaceTextureUpdated(surface)
                val expected = target.getAndSet(0L)
                if (expected == 0L || samples.size >= 15) return
                val delta = (System.nanoTime() - expected) / 1000L
                if (delta !in -80000L..80000L) return
                samples.add(delta)
                if (samples.size == 15) {
                    val sorted = samples.sorted()
                    if (sorted[11] - sorted[3] < 20000L) correctionUs = sorted[7]
                }
            }
        }
        handler.videoTimeCallback = { timeUs ->
            val release = videoTargetNs
            if (release > 0 && kotlin.math.abs(timeUs - videoPtsUs) < 50000L) {
                target.set(release + (timeUs - videoPtsUs) * 1000L)
            }
            texture.requestRender(timeUs - renderOffsetUs + correctionUs)
        }
        refresh()
    }

    fun detach() {
        handler.videoTimeCallback = null
        overlay?.let { (it.parent as? ViewGroup)?.removeView(it) }
        overlay = null
    }

    fun updateTracks(tracks: Tracks) {
        selectedSidecar = tracks.groups.asSequence()
            .filter { it.type == C.TRACK_TYPE_TEXT && it.isSelected }
            .flatMap { group ->
                (0 until group.length).asSequence()
                    .filter { group.isTrackSelected(it) }
                    .map { group.getTrackFormat(it) }
            }
            .any { it.id?.substringAfterLast(':')?.startsWith("sidecar-") == true }
        updateRenderOffset()
    }

    fun setOffsets(manualUs: Long, hlsUs: Long) {
        manualOffsetUs = manualUs
        hlsOffsetUs = hlsUs
        updateRenderOffset()
    }

    fun setFontScale(scale: Float) {
        fontScale = scale
        handler.render?.setFontScale(scale)
        refresh()
    }

    fun setCustomFontPath(path: String?) {
        if (customFontPath == path) return
        customFontPath = path
        if (handler.hasTracks() && path != null) addFontFromFile(path)
    }

    fun addExtractedFont(name: String, bytes: ByteArray) {
        if (bytes.isNotEmpty()) handler.addFont(name, bytes)
    }

    private fun addFontFromFile(path: String) {
        val file = File(path)
        try {
            handler.addFont(file.name, file.readBytes())
        } catch (error: Exception) {
            Log.w("Media3Libass", "无法加载字幕字体", error)
        }
    }

    fun release() {
        detach()
        handler.renderCallback = null
        handler.release()
    }

    private fun addFontFromAsset(path: String) {
        try {
            context.assets.open("flutter_assets/$path").use {
                handler.addFont(path.substringAfterLast('/'), it.readBytes())
            }
        } catch (error: Exception) {
            Log.w("Media3Libass", "无法加载字幕默认字体", error)
        }
    }

    private fun updateRenderOffset() {
        // libass 直接读取提取阶段的原始时间，需与 Cove 的字幕采样偏移保持一致。
        renderOffsetUs = manualOffsetUs + if (selectedSidecar) hlsOffsetUs else 0L
        refresh()
    }

    private fun refresh() {
        if (handler.videoTime >= 0) {
            overlay?.requestRender(handler.videoTime - renderOffsetUs + correctionUs)
        }
    }
}

@UnstableApi
internal class DvPlaybackPath(context: Context) {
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
}

internal fun playbackExtractors(path: DvPlaybackPath, parser: SubtitleParser.Factory, ass: Media3Libass?): ExtractorsFactory {
    val defaults = streamingExtractors().setSubtitleParserFactory(parser)
    return ExtractorsFactory {
        val mode = if (path.allowConversion) path.mode else DvConversionMode.DISABLED
        defaults.createExtractors().map { extractor ->
            val inner = if (extractor is MatroskaExtractor) ass?.mkvExtractor() ?: extractor else extractor
            val video = if ((mode != DvConversionMode.DISABLED && inner is MatroskaExtractor) ||
                inner is Mp4Extractor || inner is FragmentedMp4Extractor
            ) DoviExtractorWrapper(inner, mode, onTrack = { track ->
                path.recordConversion(mode, track)
            }) else inner
            if (inner is MatroskaExtractor) CuelessSeekExtractorWrapper(video) else video
        }.toTypedArray()
    }
}
