package com.coveplayer.app

import android.content.Context
import android.content.SharedPreferences
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import okhttp3.OkHttpClient
import java.net.Socket
import java.security.KeyStore
import java.security.MessageDigest
import java.security.cert.CertificateException
import java.security.cert.X509Certificate
import javax.net.ssl.*

internal object TrustedCertificates {
    private lateinit var storage: SharedPreferences
    @Volatile private var pins = emptyMap<String, String>()
    @Volatile private var retired = emptySet<Pair<String, String>>()
    private var channel: MethodChannel? = null

    fun init(context: Context) {
        storage = context.getSharedPreferences("cove_local_pins", Context.MODE_PRIVATE)
        pins = storage.all.mapValues { it.value as String }
    }

    fun bind(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "cove_player/trusted_certificates").apply {
            setMethodCallHandler { call, result ->
                if (call.method != "replace") return@setMethodCallHandler result.notImplemented()
                val next = (call.arguments as Map<*, *>).entries.associate { it.key as String to it.value as String }
                val edit = storage.edit().clear()
                next.forEach { (key, value) -> edit.putString(key, value) }
                if (edit.commit()) {
                    retired = retired + pins.toList().filter { (k, v) -> next[k] != v }
                    pins = next
                    result.success(null)
                } else result.error("storage", "证书信任记录保存失败", null)
            }
        }
    }

    fun fingerprint(bytes: ByteArray) = MessageDigest.getInstance("SHA-256").digest(bytes)
        .joinToString(":") { "%02X".format(it.toInt() and 255) }

    fun accepts(system: Boolean, expected: String?, actual: String) =
        if (expected == null) system else expected == actual

    private fun check(host: String, port: Int, leaf: X509Certificate, system: Boolean): Boolean {
        val key = "${host.lowercase()}:$port"
        val actual = fingerprint(leaf.encoded)
        if (accepts(system, pins[key], actual)) return true
        val details = mapOf("host" to host, "port" to port, "fingerprint" to actual,
            "issuer" to leaf.issuerX500Principal.name, "subject" to leaf.subjectX500Principal.name,
            "start" to leaf.notBefore.time, "end" to leaf.notAfter.time)
        Handler(Looper.getMainLooper()).post { channel?.invokeMethod("rejected", details) }
        return false
    }

    private val system by lazy {
        TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm()).apply {
            init(null as KeyStore?)
        }.trustManagers.filterIsInstance<X509TrustManager>().single()
    }

    private object Manager : X509ExtendedTrustManager() {
        override fun getAcceptedIssuers() = system.acceptedIssuers
        override fun checkClientTrusted(chain: Array<X509Certificate>, auth: String) = system.checkClientTrusted(chain, auth)
        override fun checkClientTrusted(chain: Array<X509Certificate>, auth: String, socket: Socket) = checkClientTrusted(chain, auth)
        override fun checkClientTrusted(chain: Array<X509Certificate>, auth: String, engine: SSLEngine) = checkClientTrusted(chain, auth)
        override fun checkServerTrusted(chain: Array<X509Certificate>, auth: String) = system.checkServerTrusted(chain, auth)
        override fun checkServerTrusted(chain: Array<X509Certificate>, auth: String, engine: SSLEngine) =
            validate(chain, engine.handshakeSession) {
                (system as? X509ExtendedTrustManager)?.checkServerTrusted(chain, auth, engine)
                    ?: system.checkServerTrusted(chain, auth)
            }
        override fun checkServerTrusted(chain: Array<X509Certificate>, auth: String, socket: Socket) =
            validate(chain, (socket as? SSLSocket)?.handshakeSession) {
                (system as? X509ExtendedTrustManager)?.checkServerTrusted(chain, auth, socket)
                    ?: system.checkServerTrusted(chain, auth)
            }

        private fun validate(chain: Array<X509Certificate>, session: SSLSession?, verify: () -> Unit) {
            if (session == null) return verify()
            val valid = try { verify(); true } catch (_: CertificateException) { false }
            if (!check(session.peerHost, session.peerPort, chain.first(), valid)) {
                throw CertificateException("服务器证书未信任或指纹已变化 " + fingerprint(chain.first().encoded))
            }
        }
    }

    fun configure(builder: OkHttpClient.Builder): OkHttpClient.Builder {
        val context = SSLContext.getInstance("TLS").apply { init(null, arrayOf(Manager), null) }
        val verifier = OkHttpClient().hostnameVerifier
        return builder.sslSocketFactory(context.socketFactory, Manager)
            .hostnameVerifier { host, session ->
                val leaf = session.peerCertificates.first() as X509Certificate
                val valid = verifier.verify(host, session)
                check(host, session.peerPort, leaf, valid)
            }
            .addNetworkInterceptor { chain ->
                val request = chain.request()
                val url = request.url
                if (url.isHttps) {
                    val session = (chain.connection()?.socket() as? SSLSocket)?.session
                    val leaf = session?.peerCertificates?.firstOrNull() as? X509Certificate
                    // 已撤销的例外不能借助旧连接或恢复的 TLS 会话继续请求。
                    val key = "${url.host.lowercase()}:${url.port}"
                    if (leaf == null || !check(url.host, url.port, leaf,
                            (key to fingerprint(leaf.encoded)) !in retired)) {
                        throw SSLPeerUnverifiedException("服务器证书指纹已变化")
                    }
                }
                chain.proceed(request)
            }
    }
}
