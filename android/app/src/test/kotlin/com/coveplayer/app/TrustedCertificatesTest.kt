package com.coveplayer.app

import org.junit.Assert.*
import org.junit.Test

class TrustedCertificatesTest {
    @Test fun exactLeafRequired() {
        val a = TrustedCertificates.fingerprint(byteArrayOf(1))
        val b = TrustedCertificates.fingerprint(byteArrayOf(2))
        assertTrue(TrustedCertificates.accepts(false, a, a))
        assertFalse(TrustedCertificates.accepts(false, a, b))
        assertFalse(TrustedCertificates.accepts(true, a, b))
        assertFalse(TrustedCertificates.accepts(false, null, b))
        assertTrue(TrustedCertificates.accepts(true, null, b))
    }
}
