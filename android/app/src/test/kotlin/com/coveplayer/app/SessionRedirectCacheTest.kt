package com.coveplayer.app

import java.io.IOException
import java.io.InterruptedIOException
import java.net.SocketTimeoutException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SessionRedirectCacheTest {
    private val primary = "https://emby.example.com/Videos/1/original.strm"
    private val cdn = "https://cdn.example.com/video.mkv"

    @Test fun skipsNoStoreAndNoCache() {
        val cache = SessionRedirectCache(primary, elapsedMs = { 0L }, wallClockSeconds = { 1_700_000_000L })
        cache.record(cdn, mapOf("Cache-Control" to listOf("no-store")))
        assertNull(cache.get())
        cache.record(cdn, mapOf("Cache-Control" to listOf("private, no-cache")))
        assertNull(cache.get())
    }

    @Test fun skipsExpiredOrShortMaxAge() {
        val cache = SessionRedirectCache(primary, elapsedMs = { 0L }, wallClockSeconds = { 1_700_000_000L })
        cache.record(cdn, mapOf("Cache-Control" to listOf("max-age=0")))
        assertNull(cache.get())
        cache.record(cdn, mapOf("Cache-Control" to listOf("max-age=10")))
        assertNull(cache.get())
        cache.record(cdn, mapOf("Cache-Control" to listOf("max-age=15")))
        assertNull(cache.get())
    }

    @Test fun appliesMaxAgeSafetyBufferAndInvalidate() {
        var nowMs = 1_000L
        val cache = SessionRedirectCache(primary, elapsedMs = { nowMs }, wallClockSeconds = { 1_700_000_000L })
        cache.record(cdn, mapOf("Cache-Control" to listOf("max-age=60")))
        assertEquals(cdn, cache.get())
        nowMs = 45_999L
        assertEquals(cdn, cache.get())
        nowMs = 46_000L
        assertNull(cache.get())

        cache.record(cdn, mapOf("Cache-Control" to listOf("max-age=60")))
        cache.invalidate("https://other.example.com/video.mkv")
        assertEquals(cdn, cache.get())
        cache.invalidate(cdn)
        assertNull(cache.get())
    }

    @Test fun honorsSignedUrlExpiresParameter() {
        var elapsed = 0L
        val wall = 1_700_000_000L
        val cache = SessionRedirectCache(primary, elapsedMs = { elapsed }, wallClockSeconds = { wall })

        val expiredUrl = "$cdn?expires=${wall + 10}"
        cache.record(expiredUrl, emptyMap())
        assertNull(cache.get())

        val validUrl = "$cdn?expires=${wall + 40}"
        cache.record(validUrl, emptyMap())
        assertEquals(validUrl, cache.get())
        elapsed = 24_999L
        assertEquals(validUrl, cache.get())
        elapsed = 25_000L
        assertNull(cache.get())
    }

    @Test fun fallbackOnlyForNonCanceledIoErrors() {
        assertTrue(shouldFallbackFromCachedRedirect(SocketTimeoutException("timeout"), threadInterrupted = false))
        assertTrue(shouldFallbackFromCachedRedirect(IOException("reset"), threadInterrupted = false))
        assertFalse(shouldFallbackFromCachedRedirect(InterruptedIOException("canceled"), threadInterrupted = false))
        assertFalse(shouldFallbackFromCachedRedirect(IOException("canceled"), threadInterrupted = true))
        assertFalse(shouldFallbackFromCachedRedirect(IllegalStateException("bug"), threadInterrupted = false))
    }
}
