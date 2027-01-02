package com.coveplayer.app

import java.nio.file.Files
import org.junit.Assert.*
import org.junit.Test

class DiscPipelineTest {
    @Test fun seek() {
        val index = ClpiSeekIndex(0, 500000, longArrayOf(0,120000,250000,420000), longArrayOf(0,20,40,60))
        val point = ClpiSeekMap(index, 18800).getSeekPoints(278000).first
        assertEquals(40L * 188, point.position)
    }
    @Test fun fallback() {
        assertFalse(DvP5Adapter.supported(33) { false })
        assertFalse(DvP5Adapter.supported(33) { error("GL") })
        val gate = DolbyVisionRpuParser.P5RecoveryGate()
        val miss = gate.evaluate(DolbyVisionRpuParser.ParsedRpu.DEFAULT,1) as DolbyVisionRpuParser.P5RecoveryGate.Decision.Suppress
        gate.onFlush()
        assertFalse(gate.shouldFire(miss.scheduleToken!!))
    }
    @Test fun clear() {
        val root = Files.createTempDirectory("cove-cache").toFile()
        try {
            val live = root.resolve("media3").apply { mkdir() }
            live.resolve("old").writeText("old")
            val trash = detachCacheDirectory(live)!!
            live.mkdir()
            live.resolve("new").writeText("new")
            trash.deleteRecursively()
            assertTrue(live.resolve("new").exists())
        } finally { root.deleteRecursively() }
    }
}
