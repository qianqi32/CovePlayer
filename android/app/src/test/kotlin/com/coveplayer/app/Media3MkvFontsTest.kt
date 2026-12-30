package com.coveplayer.app

import com.sun.net.httpserver.HttpServer
import java.net.InetSocketAddress
import java.util.concurrent.atomic.AtomicBoolean
import org.junit.Assert.assertEquals
import org.junit.Test

class Media3MkvFontsTest {
    private fun element(id: Int, data: ByteArray): ByteArray {
        val tag = id.toString(16).chunked(2).map { it.toInt(16).toByte() }.toByteArray()
        return tag + byteArrayOf((64 + data.size / 256).toByte(), data.size.toByte()) + data
    }

    private fun read(bytes: ByteArray, status: Int = 206): List<String> {
        val server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        server.createContext("/") { request ->
            val (start, end) = request.requestHeaders.getFirst("Range").removePrefix("bytes=").split('-').map { it.toInt() }
            val last = minOf(end, bytes.lastIndex)
            request.responseHeaders.add("Content-Range", "bytes $start-$last/${bytes.size}")
            request.sendResponseHeaders(status, (last - start + 1).toLong())
            request.responseBody.use { it.write(bytes, start, last - start + 1) }
        }
        server.start()
        try {
            val fonts = mutableListOf<String>()
            Media3MkvFonts.extract("http://127.0.0.1:${server.address.port}/", emptyMap(), AtomicBoolean()) { name, data ->
                assertEquals("abc", String(data))
                fonts.add(name)
            }
            return fonts
        } finally {
            server.stop(0)
        }
    }

    private fun file(name: String) = element(0x61A7, element(0x466E, name.toByteArray()) +
        element(0x4660, "application/octet-stream".toByteArray()) + element(0x465C, "abc".toByteArray()))
    private val segment = byteArrayOf(0x18, 0x53, 0x80.toByte(), 0x67, -1)

    @Test fun directAndRangeRefusal() {
        val movie = segment + element(0x1941A469, file("test.ttf") + file("image.jpg"))
        assertEquals(listOf("test.ttf"), read(movie))
        assertEquals(emptyList<String>(), read(movie, 200))
    }

    @Test fun seekHeadUsesSegmentRelativeOffset() {
        val seek = element(0x114D9B74, element(0x4DBB,
            element(0x53AB, byteArrayOf(0x19, 0x41, 0xA4.toByte(), 0x69)) +
                element(0x53AC, byteArrayOf(4, 0, 0))))
        val movie = segment + seek.copyOf(262144) + element(0x1941A469, file("sub.woff2"))
        assertEquals(listOf("sub.woff2"), read(movie))
    }

    @Test fun capsAttachmentCountAndSize() {
        val files = (1..101).fold(byteArrayOf()) { bytes, i -> bytes + file("$i.ttf") }
        assertEquals(100, read(segment + element(0x1941A469, files)).size)
        assertEquals(0, read(segment + byteArrayOf(0x19, 0x41, 0xA4.toByte(), 0x69, 0x12, 0, 0, 1)).size)
    }
}
