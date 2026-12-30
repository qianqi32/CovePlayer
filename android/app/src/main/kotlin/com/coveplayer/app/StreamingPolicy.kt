package com.coveplayer.app

import android.app.ActivityManager
import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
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

internal fun startupBuffers(context: Context, uri: Uri, offline: Boolean, profile: String): Pair<Int, Int> {
    if (profile == "stable") return 2500 to 5000
    if (profile == "fast" || offline || uri.scheme !in setOf("http", "https")) return 500 to 1500
    val host = uri.host.orEmpty().lowercase()
    val lan = host == "localhost" || host.endsWith(".local") || host == "[::1]" ||
        (android.util.Patterns.IP_ADDRESS.matcher(host).matches() &&
            (host.startsWith("10.") || host.startsWith("192.168.") || host.startsWith("127.") ||
                host.startsWith("172.") && host.substringAfter('.').substringBefore('.').toIntOrNull()?.let { it in 16..31 } == true))
    if (lan) return 500 to 1500
    val network = try {
        val manager = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        manager.getNetworkCapabilities(manager.activeNetwork)
    } catch (_: SecurityException) { null }
    if (network != null) {
        val speed = network.linkDownstreamBandwidthKbps
        if (network.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) || speed in 1..4000) return 2000 to 4000
        if (network.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) && speed >= 20000) return 800 to 2000
    }
    return 1200 to 3000
}

internal fun memoryBoundBytes(context: Context, requested: Int): Int {
    val manager = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
    val memory = ActivityManager.MemoryInfo().also(manager::getMemoryInfo)
    val mib = 1024 * 1024
    val cap = if (memory.lowMemory || manager.isLowRamDevice) 16 else
        minOf(128, manager.memoryClass / 3, (memory.availMem / mib / 8).toInt()).coerceAtLeast(16)
    return requested.coerceIn(16 * mib, cap * mib)
}
