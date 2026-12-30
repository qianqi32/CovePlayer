package com.coveplayer.app

import android.net.Uri
import androidx.media3.common.util.UnstableApi
import androidx.media3.extractor.DefaultExtractorsFactory
import androidx.media3.extractor.mkv.MatroskaExtractor

private val volatileParameters = setOf("api_key", "token", "playsessionid", "x-emby-token", "x-emby-device-id")

internal fun stableStreamUrl(url: String): String {
    val uri = Uri.parse(url)
    val query = uri.encodedQuery ?: return url
    val retained = query.split('&').filterNot {
        Uri.decode(it.substringBefore('=')).lowercase() in volatileParameters
    }
    return uri.buildUpon().encodedQuery(retained.joinToString("&").ifEmpty { null }).build().toString()
}

@UnstableApi
// Media3 1.11.1 尚无延迟 Cues 标志。仅网络流跳过起播尾探测，保留本地索引。
internal fun streamingExtractors(remote: Boolean) = DefaultExtractorsFactory().apply {
    if (remote) setMatroskaExtractorFlags(MatroskaExtractor.FLAG_DISABLE_SEEK_FOR_CUES)
}
