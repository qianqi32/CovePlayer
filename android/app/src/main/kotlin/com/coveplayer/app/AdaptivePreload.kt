package com.coveplayer.app

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.util.UnstableApi
import androidx.media3.common.util.UriUtil
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.exoplayer.dash.DashSegmentIndex
import androidx.media3.exoplayer.dash.DashUtil
import androidx.media3.exoplayer.dash.DashWrappingSegmentIndex
import androidx.media3.exoplayer.dash.manifest.DashManifestParser
import androidx.media3.exoplayer.dash.manifest.RangedUri
import androidx.media3.exoplayer.hls.playlist.HlsMediaPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsMultivariantPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsPlaylistParser
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.util.concurrent.atomic.AtomicBoolean

@UnstableApi
internal class AdaptivePreload(
    private val upstream: DataSource.Factory,
    private val cacheOnly: DataSource.Factory,
    private val cancellation: AtomicBoolean,
    private val positionUs: Long,
) {
    class Unsupported : IOException()
    private val parts = mutableListOf<() -> DataSpec>()
    private var manifestBudget = 1024 * 1024

    private fun requireVod(condition: Boolean) {
        if (!condition) throw Unsupported()
    }

    private fun checkUrl(uri: Uri) {
        requireVod(uri.scheme in setOf("https", "http") && !uri.host.isNullOrEmpty() && uri.userInfo == null)
    }

    private fun <T> manifest(uri: Uri, parse: (Uri, java.io.InputStream) -> T): T {
        checkUrl(uri)
        val input = upstream.createDataSource()
        val bytes = ByteArrayOutputStream()
        try {
            if (cancellation.get()) throw IOException("Canceled")
            input.open(DataSpec(uri))
            val resolved = input.uri ?: uri
            checkUrl(resolved)
            val buffer = ByteArray(16384)
            while (!cancellation.get()) {
                val count = input.read(buffer, 0, minOf(buffer.size, manifestBudget + 1))
                if (count == C.RESULT_END_OF_INPUT) return parse(resolved, bytes.toByteArray().inputStream())
                manifestBudget -= count
                requireVod(manifestBudget >= 0)
                bytes.write(buffer, 0, count)
            }
            throw IOException("Canceled")
        } finally {
            input.close()
        }
    }

    private fun spec(uri: Uri, offset: Long, length: Long): DataSpec {
        checkUrl(uri)
        requireVod(offset >= 0 && (length == C.LENGTH_UNSET.toLong() || length > 0))
        return DataSpec.Builder().setUri(uri).setPosition(offset).setLength(length).build()
    }

    fun segments(uri: Uri, hls: Boolean): List<() -> DataSpec> {
        if (hls) {
            val playlist = manifest(uri, HlsPlaylistParser()::parse)
            when (playlist) {
                is HlsMediaPlaylist -> addPlaylist(playlist)
                is HlsMultivariantPlaylist -> {
                    requireVod(playlist.sessionKeyDrmInitData.isEmpty())
                    val variant = playlist.variants.minByOrNull { it.format.bitrate.takeIf { b -> b > 0 } ?: Int.MAX_VALUE }
                        ?: throw Unsupported()
                    val parser = HlsPlaylistParser(playlist, null)
                    addPlaylist(manifest(variant.url, parser::parse) as? HlsMediaPlaylist ?: throw Unsupported())
                    playlist.audios.filter { it.groupId == variant.audioGroupId }
                        .maxByOrNull { it.format.selectionFlags and C.SELECTION_FLAG_DEFAULT }?.url?.let {
                            addPlaylist(manifest(it, parser::parse) as? HlsMediaPlaylist ?: throw Unsupported())
                        }
                }
                else -> throw Unsupported()
            }
        } else {
            val dash = manifest(uri, DashManifestParser()::parse)
            requireVod(!dash.dynamic && dash.periodCount > 0)
            val periodIndex = (dash.periodCount - 1 downTo 0).firstOrNull {
                dash.getPeriod(it).startMs * 1000 <= positionUs
            } ?: throw Unsupported()
            val period = dash.getPeriod(periodIndex)
            val periodPositionUs = positionUs - period.startMs * 1000
            val durationUs = dash.getPeriodDurationUs(periodIndex)
            requireVod(durationUs == C.TIME_UNSET || periodPositionUs < durationUs)
            for (type in listOf(C.TRACK_TYPE_VIDEO, C.TRACK_TYPE_AUDIO)) {
                val group = period.adaptationSets.firstOrNull { it.type == type } ?: continue
                val rep = group.representations.filter { it.format.drmInitData == null }
                    .minByOrNull { it.format.bitrate } ?: throw Unsupported()
                val base = rep.baseUrls.firstOrNull()?.url ?: throw Unsupported()
                fun rangeSpec(range: RangedUri) = spec(range.resolveUri(base), range.start, range.length)
                fun mediaSegment(index: DashSegmentIndex): DataSpec {
                    requireVod(index.getSegmentCount(durationUs) != 0L)
                    val number = index.getSegmentNum(periodPositionUs, durationUs)
                    return rangeSpec(index.getSegmentUrl(number))
                }
                rep.initializationUri?.let { init -> parts.add { rangeSpec(init) } }
                val index = rep.index
                if (index != null) {
                    parts.add { mediaSegment(index) }
                } else {
                    val indexRange = rep.indexUri ?: throw Unsupported()
                    requireVod(rep.initializationUri != null)
                    parts.add { rangeSpec(indexRange) }
                    // 前两个区间写入后才解析外置索引。禁止解析器绕过预读限额回源。
                    parts.add {
                        val chunks = DashUtil.loadChunkIndex(cacheOnly.createDataSource(), type, rep, 0)
                            ?: throw Unsupported()
                        mediaSegment(DashWrappingSegmentIndex(chunks, rep.presentationTimeOffsetUs))
                    }
                }
            }
        }
        requireVod(parts.isNotEmpty())
        return parts.toList()
    }

    private fun addPlaylist(playlist: HlsMediaPlaylist) {
        requireVod(playlist.hasEndTag && playlist.protectionSchemes == null)
        val target = playlist.segments.lastOrNull { it.relativeStartTimeUs <= positionUs }
            ?: throw Unsupported()
        requireVod(positionUs - target.relativeStartTimeUs < target.durationUs)
        for (segment in listOfNotNull(target.initializationSegment, target)) {
            requireVod(!segment.hasGapTag && segment.drmInitData == null && segment.fullSegmentEncryptionKeyUri == null)
            val uri = UriUtil.resolveToUri(playlist.baseUri, segment.url)
            parts.add { spec(uri, segment.byteRangeOffset, segment.byteRangeLength) }
        }
    }
}
