package com.coveplayer.app

import org.junit.Assert.*
import org.junit.Test

class PlaybackPolicyTest {
    @Test fun signedExpiry() {
        var elapsed = 0L
        val cache = SessionRedirectCache("https://origin.invalid", { elapsed }, { 1704067200L })
        for (query in listOf("auth_key=1704067220-x", "wsabstime=1704067220", "t=1704067200&ttl=20",
            "x-amz-date=20240101T000000Z&x-amz-expires=20")) {
            cache.record("https://cdn.invalid/?$query", emptyMap())
            assertNotNull(cache.get())
            elapsed += 5001
            assertNull(cache.get())
        }
    }
    @Test fun gain() {
        assertEquals(0.85, softLimit(0.85), 0.0)
        assertTrue(softLimit(1.0) in 0.95..0.99)
        assertEquals(-softLimit(2.0), softLimit(-2.0), 0.0)
    }
    @Test fun surface() {
        val policy = AssSurfacePolicy.from(mapOf("exoAssRenderMode" to "canvas", "exoAssMaxRenderPixels" to 921600))
        assertTrue(policy.canvas)
        assertEquals(1280 to 720, policy.size(3840, 2160))
        assertTrue(runCatching { AssSurfacePolicy.from(mapOf("exoAssMaxRenderPixels" to -1)) }.isFailure)
    }
}
