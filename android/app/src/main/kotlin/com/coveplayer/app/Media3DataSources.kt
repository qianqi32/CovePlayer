package com.coveplayer.app

import android.net.Uri
import android.content.Context
import android.os.SystemClock
import android.util.Log
import androidx.media3.datasource.BaseDataSource
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.datasource.HttpDataSource
import androidx.media3.datasource.TransferListener
import androidx.media3.datasource.okhttp.OkHttpDataSource
import okhttp3.OkHttpClient
import java.util.concurrent.TimeUnit
import okhttp3.Protocol
import okhttp3.Credentials
import java.io.IOException
import java.io.InterruptedIOException
import java.net.InetSocketAddress
import java.net.Proxy
import java.net.ProxySelector
import java.net.SocketAddress
import java.net.SocketTimeoutException
import java.net.URI
import java.net.URLDecoder
import java.nio.charset.StandardCharsets
import java.security.SecureRandom
import java.security.cert.X509Certificate
import java.time.LocalDateTime
import java.time.ZoneOffset
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale
import javax.net.ssl.SSLContext
import javax.net.ssl.X509TrustManager

/**
 * CacheDataSource asks its upstream only when a cached span is missing. This
 * source deliberately has no transport implementation, so an offline cache
 * miss cannot issue an HTTP request.
 */
internal class OfflineCacheOnlyDataSourceFactory : DataSource.Factory {
    override fun createDataSource(): DataSource = OfflineCacheOnlyDataSource()
}

private class OfflineCacheOnlyDataSource : BaseDataSource(false) {
    override fun open(dataSpec: DataSpec): Long {
        transferInitializing(dataSpec)
        throw OfflineCacheMissException()
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int =
        throw OfflineCacheMissException()

    override fun getUri(): Uri? = null

    override fun close() = Unit
}

private class OfflineCacheMissException : IOException("Offline media is incomplete.")

internal class CoveMediaProxyRoute private constructor(
    val mode: String,
    private val host: String,
    private val port: Int,
    private val username: String,
    private val password: String,
    private val bypassLan: Boolean,
    private val domains: List<String>,
) {
    companion object {
        fun fromMap(raw: Map<*, *>?): CoveMediaProxyRoute {
            val mode = raw?.get("mode") as? String ?: "direct"
            require(mode in setOf("direct", "system", "http", "socks5"))
            val host = raw?.get("host") as? String ?: ""
            val port = (raw?.get("port") as? Number)?.toInt() ?: 0
            if (mode == "http" || mode == "socks5") require(host.isNotBlank() && port in 1..65535)
            val domains = (raw?.get("proxyDomains") as? List<*>)
                ?.map { it as? String ?: throw IllegalArgumentException("Invalid proxy domain") }
                ?: emptyList()
            return CoveMediaProxyRoute(
                mode,
                host,
                port,
                raw?.get("username") as? String ?: "",
                raw?.get("password") as? String ?: "",
                raw?.get("bypassLan") == true,
                domains,
            )
        }
    }

    fun sameConfiguration(other: CoveMediaProxyRoute): Boolean =
        mode == other.mode && host == other.host && port == other.port &&
            username == other.username && password == other.password &&
            bypassLan == other.bypassLan && domains == other.domains

    fun configure(builder: OkHttpClient.Builder): OkHttpClient.Builder {
        if (mode == "system") return builder
        if (mode == "direct") return builder.proxy(Proxy.NO_PROXY)
        val address = InetSocketAddress.createUnresolved(host, port)
        val proxy = Proxy(if (mode == "socks5") Proxy.Type.SOCKS else Proxy.Type.HTTP, address)
        builder.proxySelector(object : ProxySelector() {
            override fun select(uri: URI): List<Proxy> {
                val destination = uri.host?.lowercase() ?: return listOf(Proxy.NO_PROXY)
                if (destination == "localhost" || destination == "127.0.0.1" ||
                    destination == "::1") return listOf(Proxy.NO_PROXY)
                if (bypassLan && isLan(destination)) return listOf(Proxy.NO_PROXY)
                if (domains.isNotEmpty() && domains.none {
                    destination == it.lowercase() || destination.endsWith(".${it.lowercase()}")
                }) return listOf(Proxy.NO_PROXY)
                return listOf(proxy)
            }

            override fun connectFailed(uri: URI, sa: SocketAddress, ioe: IOException) = Unit
        })
        if (mode == "http" && username.isNotEmpty()) {
            builder.proxyAuthenticator { _, response ->
                if (response.request.header("Proxy-Authorization") != null) null
                else response.request.newBuilder()
                    .header("Proxy-Authorization", Credentials.basic(username, password))
                    .build()
            }
        }
        return builder
    }

    private fun isLan(host: String): Boolean {
        if (host == "localhost" || host.endsWith(".local") ||
            !host.contains('.') && !host.contains(':')) return true
        val parts = host.split('.').map { it.toIntOrNull() }
        if (parts.size == 4 && parts.all { it != null && it in 0..255 }) {
            val first = parts[0]!!
            val second = parts[1]!!
            return first == 10 || first == 127 || first == 192 && second == 168 ||
                first == 172 && second in 16..31 || first == 169 && second == 254
        }
        return host == "::1" || host.startsWith("fc") || host.startsWith("fd") ||
            host.startsWith("fe8") || host.startsWith("fe9") ||
            host.startsWith("fea") || host.startsWith("feb")
    }
}

internal fun primaryMediaClient(
    primaryUrl: String,
    headers: Map<String, String>,
    ignoreInvalidCertificates: Boolean,
    mediaProxyRoute: CoveMediaProxyRoute,
    http2Enabled: Boolean,
): OkHttpClient {
    val base = if (ignoreInvalidCertificates) insecureHttpClient() else mediaClient
    val builder = mediaProxyRoute.configure(base.newBuilder().connectionPool(mediaConnectionPool))
    builder.addNetworkInterceptor { chain ->
        val request = chain.request()
        val target = request.url
        val origin = Uri.parse(primaryUrl)
        val sameOrigin = target.host.equals(origin.host, true) && target.scheme == origin.scheme &&
            target.port == (if (origin.port != -1) origin.port else if (origin.scheme == "https") 443 else 80)
        if (sameOrigin) chain.proceed(request) else {
            val safe = request.newBuilder()
            headers.keys.filterNot { it.equals("User-Agent", true) || it.equals("Accept-Encoding", true) }
                .forEach { safe.removeHeader(it) }
            chain.proceed(safe.build())
        }
    }
    if (!http2Enabled) builder.protocols(listOf(Protocol.HTTP_1_1))
    return builder.followSslRedirects(true).build()
}

private val mediaConnectionPool = okhttp3.ConnectionPool()
private val mediaClient by lazy { OkHttpClient.Builder()
    .connectTimeout(10, TimeUnit.SECONDS)
    .readTimeout(20, TimeUnit.SECONDS)
    .writeTimeout(15, TimeUnit.SECONDS)
    .connectionPool(mediaConnectionPool)
    .build() }

/** Applies negotiated headers only to the primary media URI. */
internal class PrimaryMediaHeadersDataSourceFactory(
    private val primaryUrl: String,
    private val headers: Map<String, String>,
    ignoreInvalidCertificates: Boolean,
    mediaProxyRoute: CoveMediaProxyRoute,
    http2Enabled: Boolean,
    private val requestInitialRange: Boolean = false,
    private val onPrimaryResponse: ((Map<String, Any?>) -> Unit)? = null,
) : DataSource.Factory {
    private val httpFactory: HttpDataSource.Factory = if (
        ignoreInvalidCertificates || mediaProxyRoute.mode != "system" || http2Enabled
    ) {
        OkHttpDataSource.Factory(
            primaryMediaClient(primaryUrl, headers, ignoreInvalidCertificates, mediaProxyRoute, http2Enabled),
        )
            .setUserAgent(CoveNetworkPolicy.USER_AGENT)
    } else {
        // Some STRM/Emby gateways expose the authenticated HTTPS endpoint but
        // redirect the actual file to an HTTP object-store URL. Media3 rejects
        // this cross-protocol redirect by default, leaving playback at 307.
        DefaultHttpDataSource.Factory()
            .setConnectTimeoutMs(10_000)
            .setReadTimeoutMs(20_000)
            .setUserAgent(CoveNetworkPolicy.USER_AGENT)
            .setAllowCrossProtocolRedirects(true)
    }

    private val redirectCache = SessionRedirectCache(primaryUrl)

    override fun createDataSource(): DataSource =
        PrimaryMediaHeadersDataSource(
            delegate = httpFactory.createDataSource(),
            primaryUrl = primaryUrl,
            headers = headers,
            redirectCache = redirectCache,
            requestInitialRange = requestInitialRange,
            onPrimaryResponse = onPrimaryResponse,
        )
}

internal class SessionRedirectCache(
    private val primaryUrl: String,
    private val elapsedMs: () -> Long = SystemClock::elapsedRealtime,
    private val wallClockSeconds: () -> Long = { System.currentTimeMillis() / 1000L },
) {
    @Volatile
    private var entry: Pair<String, Long>? = null

    fun get(): String? {
        val current = entry ?: return null
        if (elapsedMs() >= current.second) {
            entry = null
            return null
        }
        return current.first
    }

    fun record(finalUrl: String, responseHeaders: Map<String, List<String>>) {
        val parsed = runCatching { URI(finalUrl) }.getOrNull() ?: return
        val scheme = parsed.scheme?.lowercase(Locale.ROOT)
        if (scheme != "http" && scheme != "https") return
        if (!parsed.rawUserInfo.isNullOrEmpty() || finalUrl == primaryUrl) return
        val cacheControl = headerValue(responseHeaders, "Cache-Control")?.lowercase(Locale.ROOT).orEmpty()
        if (NO_CACHE_DIRECTIVE.containsMatchIn(cacheControl)) return

        val nowSeconds = wallClockSeconds()
        var ttlSeconds: Long? = null
        val maxAge = MAX_AGE_REGEX.find(cacheControl)?.groupValues?.getOrNull(1)?.toLongOrNull()
        if (maxAge != null) {
            val age = headerValue(responseHeaders, "Age")?.trim()?.toLongOrNull()?.coerceAtLeast(0L) ?: 0L
            val remaining = maxAge - age - SAFETY_BUFFER_SECONDS
            if (remaining <= 0L) return
            ttlSeconds = remaining.coerceAtMost(MAX_TTL_SECONDS)
        }

        val expiresHeader = headerValue(responseHeaders, "Expires")?.trim()
        if (!expiresHeader.isNullOrEmpty()) {
            val expiresEpoch = runCatching {
                ZonedDateTime.parse(expiresHeader, DateTimeFormatter.RFC_1123_DATE_TIME).toEpochSecond()
            }.getOrNull()
            val remaining = if (expiresEpoch == null) 0L else expiresEpoch - nowSeconds - SAFETY_BUFFER_SECONDS
            if (remaining <= 0L) return
            ttlSeconds = minOf(ttlSeconds ?: MAX_TTL_SECONDS, remaining.coerceAtMost(MAX_TTL_SECONDS))
        }

        val signedRemaining = signedUrlRemainingSeconds(parsed, nowSeconds)
        if (signedRemaining != null) {
            val remaining = signedRemaining - SAFETY_BUFFER_SECONDS
            if (remaining <= 0L) return
            ttlSeconds = minOf(ttlSeconds ?: MAX_TTL_SECONDS, remaining.coerceAtMost(MAX_TTL_SECONDS))
        }

        val effectiveTtlMs = (ttlSeconds ?: MAX_TTL_SECONDS).coerceIn(1L, MAX_TTL_SECONDS) * 1000L
        entry = finalUrl to (elapsedMs() + effectiveTtlMs)
    }

    fun invalidate(url: String) {
        val current = entry
        if (current?.first == url) {
            entry = null
        }
    }

    private fun headerValue(headers: Map<String, List<String>>, name: String): String? =
        headers.entries
            .firstOrNull { it.key.equals(name, ignoreCase = true) }
            ?.value?.joinToString(",")

    private fun signedUrlRemainingSeconds(uri: URI, nowSeconds: Long): Long? {
        val rawQuery = uri.rawQuery ?: return null
        val params = mutableMapOf<String, String>()
        for (pair in rawQuery.split('&')) {
            if (pair.isEmpty()) continue
            val key = URLDecoder.decode(pair.substringBefore('='), StandardCharsets.UTF_8.name())
                .lowercase(Locale.ROOT)
            val value = URLDecoder.decode(pair.substringAfter('=', ""), StandardCharsets.UTF_8.name())
            params[key] = value
        }
        var minRemaining: Long? = null
        for (key in listOf("expires", "exp", "expire", "e")) {
            val raw = params[key]?.trim() ?: continue
            val epoch = raw.toLongOrNull() ?: continue
            if (epoch in 1_000_000_000L..9_999_999_999L) {
                val remaining = epoch - nowSeconds
                minRemaining = if (minRemaining == null) remaining else minOf(minRemaining, remaining)
            }
        }
        val amzDate = params["x-amz-date"]
        val amzExpires = params["x-amz-expires"]?.toLongOrNull()
        if (amzDate != null && amzExpires != null) {
            val issuedEpoch = runCatching {
                LocalDateTime.parse(amzDate, AMZ_DATE_FORMATTER).toEpochSecond(ZoneOffset.UTC)
            }.getOrNull()
            if (issuedEpoch != null) {
                val remaining = (issuedEpoch + amzExpires) - nowSeconds
                minRemaining = if (minRemaining == null) remaining else minOf(minRemaining, remaining)
            }
        }
        return minRemaining
    }

    private companion object {
        const val MAX_TTL_SECONDS = 90L
        const val SAFETY_BUFFER_SECONDS = 15L
        val NO_CACHE_DIRECTIVE = Regex("""(?:^|,)\s*no-(?:store|cache)\b""")
        val MAX_AGE_REGEX = Regex("""(?:^|,)\s*max-age\s*=\s*"?(\d+)""")
        val AMZ_DATE_FORMATTER: DateTimeFormatter = DateTimeFormatter.ofPattern("yyyyMMdd'T'HHmmss'Z'")
    }
}

internal fun shouldFallbackFromCachedRedirect(error: Throwable, threadInterrupted: Boolean): Boolean {
    if (threadInterrupted || error !is IOException) return false
    var cause: Throwable? = error
    repeat(8) {
        val current = cause ?: return true
        if (current is InterruptedIOException && current !is SocketTimeoutException) return false
        cause = current.cause
    }
    return true
}

private fun isSameOrigin(first: Uri, second: Uri): Boolean {
    val firstScheme = first.scheme?.lowercase() ?: return false
    val secondScheme = second.scheme?.lowercase() ?: return false
    val firstPort = if (first.port != -1) first.port else if (firstScheme == "https") 443 else 80
    val secondPort = if (second.port != -1) second.port else if (secondScheme == "https") 443 else 80
    return firstScheme == secondScheme &&
        first.host.equals(second.host, ignoreCase = true) &&
        firstPort == secondPort
}

internal object CoveMediaHttp2 {
    fun enabled(context: Context): Boolean = context.getSharedPreferences("cove_rendering", Context.MODE_PRIVATE)
        .getBoolean("media_http2_enabled", false)

    fun factory(context: Context): HttpDataSource.Factory =
        if (enabled(context)) OkHttpDataSource.Factory(mediaClient)
            .setUserAgent(CoveNetworkPolicy.USER_AGENT)
        else DefaultHttpDataSource.Factory()
            .setConnectTimeoutMs(10_000)
            .setReadTimeoutMs(20_000).setUserAgent(CoveNetworkPolicy.USER_AGENT)
}

private fun insecureHttpClient(): OkHttpClient {
    val trustManager = object : X509TrustManager {
        override fun checkClientTrusted(chain: Array<X509Certificate>, authType: String) = Unit
        override fun checkServerTrusted(chain: Array<X509Certificate>, authType: String) = Unit
        override fun getAcceptedIssuers(): Array<X509Certificate> = emptyArray()
    }
    val sslContext = SSLContext.getInstance("TLS").apply {
        init(null, arrayOf(trustManager), SecureRandom())
    }
    return mediaClient.newBuilder()
        .sslSocketFactory(sslContext.socketFactory, trustManager)
        .hostnameVerifier { _, _ -> true }
        .build()
}

private class PrimaryMediaHeadersDataSource(
    private val delegate: DataSource,
    private val primaryUrl: String,
    private val headers: Map<String, String>,
    private val redirectCache: SessionRedirectCache,
    private val requestInitialRange: Boolean,
    private val onPrimaryResponse: ((Map<String, Any?>) -> Unit)?,
) : DataSource {
    private var openStartedMs = 0L
    private var initialRange = false

    override fun addTransferListener(transferListener: TransferListener) {
        delegate.addTransferListener(transferListener)
    }

    private fun applyHeaders(http: HttpDataSource?, attachSessionHeaders: Boolean) {
        http?.clearAllRequestProperties()
        if (http == null) return
        if (attachSessionHeaders) {
            headers.forEach { (name, value) -> http.setRequestProperty(name, value) }
        }
        http.setRequestProperty("User-Agent", CoveNetworkPolicy.USER_AGENT)
        // Media3 relies on byte ranges for seeking. A compressed response
        // can make the server's byte offsets meaningless and leave the
        // player advancing without producing a decodable video frame.
        http.setRequestProperty("Accept-Encoding", "identity")
    }

    override fun open(dataSpec: DataSpec): Long {
        val http = delegate as? HttpDataSource
        val isPrimary = dataSpec.uri.toString() == primaryUrl
        openStartedMs = SystemClock.elapsedRealtime()
        initialRange = false
        val cachedRedirect = if (isPrimary && http != null) redirectCache.get() else null
        Log.i(
            TAG,
            "open uri=${diagnosticUri(dataSpec.uri)} position=${dataSpec.position} length=${dataSpec.length} " +
                "primary=$isPrimary cachedRedirect=${cachedRedirect != null} " +
                "headers=${if (isPrimary) headers.keys.joinToString(",") else "none"}",
        )
        if (isPrimary && cachedRedirect != null) {
            val cachedUri = Uri.parse(cachedRedirect)
            val sameOrigin = isSameOrigin(dataSpec.uri, cachedUri)
            applyHeaders(http, attachSessionHeaders = sameOrigin)
            val redirectSpec = dataSpec.buildUpon().setUri(cachedUri).build()
            try {
                val length = delegate.open(redirectSpec)
                emitPrimaryResponse(dataSpec, http, length, usedCachedRedirect = true)
                return length
            } catch (error: IOException) {
                if (!shouldFallbackFromCachedRedirect(error, Thread.currentThread().isInterrupted)) {
                    throw error
                }
                Log.w(TAG, "cached_redirect_failed errorType=${error::class.java.name}")
                redirectCache.invalidate(cachedRedirect)
                runCatching { delegate.close() }
            }
        }
        if (isPrimary) {
            applyHeaders(http, attachSessionHeaders = true)
        } else {
            http?.clearAllRequestProperties()
        }
        // 远程直流从第一个字节即声明 Range，避免网关走整文件下载路径。
        initialRange = isPrimary && requestInitialRange && http != null &&
            dataSpec.position == 0L && dataSpec.length < 0 &&
            dataSpec.httpMethod == DataSpec.HTTP_METHOD_GET &&
            (headers.keys + dataSpec.httpRequestHeaders.keys).none { it.equals("Range", true) }
        if (initialRange) http?.setRequestProperty("Range", "bytes=0-")
        return try {
            val length = try {
                delegate.open(dataSpec)
            } catch (error: HttpDataSource.InvalidResponseCodeException) {
                if (!initialRange || error.responseCode !in listOf(400, 416) ||
                    Thread.currentThread().isInterrupted) throw error
                delegate.close()
                http?.clearRequestProperty("Range")
                initialRange = false
                delegate.open(dataSpec)
            }
            if (isPrimary && http != null) {
                val finalUri = http.uri
                if (finalUri != null && finalUri != dataSpec.uri) {
                    redirectCache.record(finalUri.toString(), http.responseHeaders)
                }
                emitPrimaryResponse(dataSpec, http, length, usedCachedRedirect = false)
            } else {
                Log.i(
                    TAG,
                    "response uri=${diagnosticUri(delegate.uri)} length=$length " +
                        "headers=${diagnosticResponseHeaders(delegate.responseHeaders)}",
                )
            }
            length
        } catch (error: Throwable) {
            Log.e(
                TAG,
                "open_failed uri=${diagnosticUri(dataSpec.uri)} final=${diagnosticUri(delegate.uri)} " +
                    "errorType=${error::class.java.name} " +
                    "httpStatus=${(error as? HttpDataSource.InvalidResponseCodeException)?.responseCode}",
            )
            throw error
        }
    }

    private fun emitPrimaryResponse(
        dataSpec: DataSpec,
        http: HttpDataSource?,
        length: Long,
        usedCachedRedirect: Boolean,
    ) {
        val initialUri = dataSpec.uri
        if (http != null && onPrimaryResponse != null) {
            val finalUri = http.uri
            val contentType = http.responseHeaders.entries
                .firstOrNull { it.key.equals("Content-Type", true) }
                ?.value?.firstOrNull()?.substringBefore(';')?.trim()?.lowercase()
            onPrimaryResponse(
                mapOf(
                    "type" to "primaryHttpResponse",
                    "responseCode" to http.responseCode,
                    "contentType" to contentType?.takeIf { it.matches(MIME_TYPE) },
                    "initialScheme" to initialUri.scheme,
                    "finalScheme" to finalUri?.scheme,
                    "urlChanged" to (usedCachedRedirect || finalUri?.let { it != initialUri } == true),
                    "rangeRequested" to (initialRange || dataSpec.position > 0 || dataSpec.length >= 0),
                    "elapsedMs" to (SystemClock.elapsedRealtime() - openStartedMs),
                    "repositioned" to (dataSpec.position > 0),
                    "cachedRedirect" to usedCachedRedirect,
                ),
            )
        }
        Log.i(
            TAG,
            "response uri=${diagnosticUri(delegate.uri)} length=$length cachedRedirect=$usedCachedRedirect " +
                "headers=${diagnosticResponseHeaders(delegate.responseHeaders)}",
        )
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int =
        delegate.read(buffer, offset, length)

    override fun getUri() = delegate.uri

    override fun getResponseHeaders(): Map<String, List<String>> =
        delegate.responseHeaders

    override fun close() {
        (delegate as? HttpDataSource)?.clearAllRequestProperties()
        delegate.close()
    }
}

private const val TAG = "CoveMedia3Http"
private val MIME_TYPE = Regex("[a-z0-9.+-]{1,32}/[a-z0-9.+-]{1,80}")

internal fun diagnosticUri(uri: Uri?): String {
    if (uri == null) return "null"
    return "${uri.scheme ?: "unknown"}://[redacted]"
}

private fun diagnosticResponseHeaders(headers: Map<String, List<String>>): String =
    headers
        .filterKeys {
            it.equals("Content-Type", true) ||
                it.equals("Content-Encoding", true) ||
                it.equals("Content-Length", true) ||
                it.equals("Content-Range", true) ||
                it.equals("Accept-Ranges", true)
        }
        .entries
        .joinToString(";") { (name, values) -> "$name=${values.joinToString("|")}" }

internal class SubtitleSizeLimitDataSourceFactory(
    private val delegateFactory: DataSource.Factory,
    private val maximumSubtitleBytes: Long,
) : DataSource.Factory {
    override fun createDataSource(): DataSource = SubtitleSizeLimitDataSource(
        delegateFactory.createDataSource(),
        maximumSubtitleBytes,
    )
}

private class SubtitleSizeLimitDataSource(
    private val delegate: DataSource,
    private val maximumSubtitleBytes: Long,
) : DataSource {
    private var limitedSubtitle = false
    private var bytesRead = 0L

    override fun addTransferListener(transferListener: TransferListener) {
        delegate.addTransferListener(transferListener)
    }

    override fun open(dataSpec: DataSpec): Long {
        limitedSubtitle = isAssSubtitleUri(dataSpec.uri)
        bytesRead = 0L
        val length = delegate.open(dataSpec)
        if (limitedSubtitle && length > maximumSubtitleBytes) {
            runCatching { delegate.close() }
            throw SubtitleTooLargeException()
        }
        return length
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
        val read = delegate.read(buffer, offset, length)
        if (limitedSubtitle && read > 0) {
            bytesRead += read
            if (bytesRead > maximumSubtitleBytes) {
                runCatching { delegate.close() }
                throw SubtitleTooLargeException()
            }
        }
        return read
    }

    override fun getUri() = delegate.uri

    override fun getResponseHeaders(): Map<String, List<String>> =
        delegate.responseHeaders

    override fun close() = delegate.close()
}

private fun isAssSubtitleUri(uri: Uri): Boolean {
    val extension = uri.path
        ?.substringAfterLast('.', "")
        ?.lowercase()
        ?: return false
    return extension == "ass" || extension == "ssa"
}

internal class SubtitleTooLargeException : IOException(
    "Subtitle exceeds the EXO ASS/SSA size limit.",
)

internal data class ExternalSubtitle(
    val url: String,
    val label: String,
    val codec: String?,
    val selectedByDefault: Boolean,
)
