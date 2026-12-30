package com.coveplayer.app

import androidx.media3.common.util.UnstableApi
import androidx.media3.extractor.DefaultExtractorsFactory
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.extractor.ts.DefaultTsPayloadReaderFactory

// 兼容重开保留 TS 的随机定位与音视频轨，忽略广播拼接元数据。
@UnstableApi
internal fun compatibleTsExtractors(parser: SubtitleParser.Factory) =
    DefaultExtractorsFactory()
        .setSubtitleParserFactory(parser)
        .setTsExtractorFlags(DefaultTsPayloadReaderFactory.FLAG_IGNORE_SPLICE_INFO_STREAM)

// 只记录异常类型和代码位置。限定名会被通用脱敏器识别成域名。
internal fun playbackCauseNames(error: Throwable): String =
    generateSequence(error) { it.cause }.take(8)
        .joinToString(" <- ") { it.javaClass.name.substringAfterLast('.') }

internal fun playbackFailureFrames(error: Throwable): String {
    val root = generateSequence(error) { it.cause }.take(8).last()
    return root.stackTrace.take(6).joinToString(" ") { frame ->
        val owner = frame.className.substringAfterLast('.')
        "$owner#${frame.methodName}:${frame.lineNumber}"
    }
}
