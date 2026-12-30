package com.coveplayer.app

import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.ExecutorService
import java.util.concurrent.Future
import java.util.concurrent.atomic.AtomicBoolean

/** 在后台从远程 Matroska 的 Attachments 中提取字体，首帧路径不等待该任务。 */
internal object Media3MkvFonts {
    private const val HEADER_BYTES = 256 * 1024
    private const val MAX_TOTAL_BYTES = 32L * 1024 * 1024
    private const val MAX_FONTS = 100
    private const val ATTACHMENTS_ID = 0x1941A469L
    private const val ATTACHED_FILE_ID = 0x61A7L
    private const val FILE_NAME_ID = 0x466EL
    private const val FILE_MIME_ID = 0x4660L
    private const val FILE_DATA_ID = 0x465CL

    data class FontRange(val name: String, val mime: String?, val start: Long, val length: Long)

    fun schedule(executor: ExecutorService, url: String, headers: Map<String, String>, cancelled: AtomicBoolean, register: (String, ByteArray) -> Unit): Future<*> =
        executor.submit {
            try {
                extract(url, headers, cancelled, register)
            } catch (error: java.io.IOException) {
                if (!cancelled.get()) android.util.Log.w("Media3MkvFonts", error.javaClass.simpleName)
            }
        }

    internal fun extract(url: String, headers: Map<String, String>, cancelled: AtomicBoolean, register: (String, ByteArray) -> Unit) {
        if (cancelled.get()) return
        val header = requestRange(url, headers, 0, HEADER_BYTES - 1L) ?: return
        val attachments = locateAttachments(header) { offset -> requestRange(url, headers, offset, offset + 11) } ?: return
        if (attachments.length <= 0 || attachments.length > MAX_TOTAL_BYTES) return
        val block = if (attachments.start >= header.size || attachments.start + attachments.length > header.size) {
            requestRange(url, headers, attachments.start, attachments.start + attachments.length - 1) ?: return
        } else header.copyOfRange(attachments.start.toInt(), (attachments.start + attachments.length).toInt())
        var total = 0L
        var count = 0
        for (font in parseFonts(block, attachments.start)) {
            if (cancelled.get() || count >= MAX_FONTS || total >= MAX_TOTAL_BYTES) return
            if (font.length <= 0 || font.length > MAX_TOTAL_BYTES - total || !isFont(font.name, font.mime)) continue
            val start = (font.start - attachments.start).toInt()
            val bytes = block.copyOfRange(start, start + font.length.toInt())
            if (cancelled.get()) return
            register(font.name, bytes)
            total += bytes.size
            count++
        }
    }

    private fun requestRange(url: String, headers: Map<String, String>, start: Long, end: Long): ByteArray? {
        val connection = (URL(url).openConnection() as? HttpURLConnection) ?: return null
        return try {
            connection.instanceFollowRedirects = false
            headers.forEach { (key, value) -> connection.setRequestProperty(key, value) }
            connection.requestMethod = "GET"
            connection.setRequestProperty("Range", "bytes=$start-$end")
            connection.setRequestProperty("Accept-Encoding", "identity")
            connection.connectTimeout = 8_000
            connection.readTimeout = 12_000
            connection.connect()
            // 服务器不支持 Range 时绝不能退化成下载整部影片。
            if (connection.responseCode != HttpURLConnection.HTTP_PARTIAL) return null
            if (connection.getHeaderField("Content-Range")?.startsWith("bytes $start-") != true) return null
            connection.inputStream.use { input ->
                val output = ByteArrayOutputStream((end - start + 1).coerceAtMost(Int.MAX_VALUE.toLong()).toInt())
                val buffer = ByteArray(32 * 1024)
                while (true) {
                    if (Thread.currentThread().isInterrupted) return null
                    val read = input.read(buffer)
                    if (read < 0) break
                    if (read == 0) continue
                    output.write(buffer, 0, read)
                    if (output.size().toLong() > end - start + 1) return null
                }
                output.toByteArray()
            }
        } finally { connection.disconnect() }
    }

    private data class Element(val id: Long, val start: Int, val size: Long) {
        val end get() = start + size
    }

    private fun ByteArray.element(at: Int): Element? {
        if (at !in indices || this[at].toInt() and 0xf0 == 0) return null
        val size = readVint(this, at + idLength(this, at)) ?: return null
        return Element(readId(this, at), at + idLength(this, at) + size.second, size.first)
    }

    private fun ByteArray.children(parent: Element) = sequence {
        var cursor = parent.start
        while (cursor < parent.end) {
            val child = element(cursor) ?: break
            if (child.end > parent.end || child.end > size) break
            yield(child)
            cursor = child.end.toInt()
        }
    }

    private fun locateAttachments(head: ByteArray, probe: (Long) -> ByteArray?): Block? {
        var item = head.element(0) ?: return null
        while (item.id != 0x18538067L) {
            if (item.end >= head.size) return null
            item = head.element(item.end.toInt()) ?: return null
        }
        val segment = item
        var cursor = segment.start
        while (cursor < segment.end) {
            val entry = head.element(cursor) ?: return null
            if (entry.end > segment.end) return null
            if (entry.id == ATTACHMENTS_ID) return Block(entry.start.toLong(), entry.size)
            if (entry.end > head.size) return null
            if (entry.id == 0x114D9B74L) {
                for (seek in head.children(entry).filter { it.id == 0x4DBBL }) {
                    val fields = head.children(seek)
                    val id = fields.firstOrNull { it.id == 0x53ABL && it.size == 4L } ?: continue
                    if (readId(head, id.start) != ATTACHMENTS_ID) continue
                    val pos = fields.firstOrNull { it.id == 0x53ACL && it.size in 1..8 } ?: continue
                    var relative = 0L
                    for (i in pos.start until pos.end.toInt()) relative = (relative shl 8) or (head[i].toLong() and 255)
                    if (relative !in 0 until segment.size) return null
                    val offset = relative + segment.start
                    val block = probe(offset)?.element(0) ?: return null
                    if (block.id != ATTACHMENTS_ID || offset + block.end > segment.end) return null
                    return Block(offset + block.start, block.size)
                }
            }
            cursor = entry.end.toInt()
        }
        return null
    }

    private fun parseFonts(bytes: ByteArray, absoluteStart: Long): List<FontRange> {
        val result = mutableListOf<FontRange>()
        for (file in bytes.children(Element(0, 0, bytes.size.toLong()))) {
            if (file.id != ATTACHED_FILE_ID) continue
            val fields = bytes.children(file)
            fun text(id: Long): String {
                val field = fields.firstOrNull { it.id == id && it.size in 1..1024 } ?: return ""
                return String(bytes, field.start, field.size.toInt(), Charsets.UTF_8).trimEnd(0.toChar())
            }
            val name = text(FILE_NAME_ID).substringAfterLast('/').substringAfterLast(92.toChar())
            val mime = text(FILE_MIME_ID)
            if (name.isBlank() || !isFont(name, mime)) continue
            val data = fields.firstOrNull { it.id == FILE_DATA_ID && it.size > 0 } ?: continue
            result += FontRange(name, mime, absoluteStart + data.start, data.size)
            if (result.size == MAX_FONTS) break
        }
        return result
    }

    private fun isFont(name: String, mime: String?): Boolean {
        val lower = name.lowercase()
        return mime?.lowercase()?.let { it.startsWith("font/") || it.startsWith("application/x-font") || it == "application/vnd.ms-opentype" } == true ||
            listOf(".ttf", ".otf", ".ttc", ".pfb", ".woff", ".woff2").any(lower::endsWith)
    }

    private data class Block(val start: Long, val length: Long)

    private fun readId(bytes: ByteArray, offset: Int): Long {
        var value = 0L
        for (i in 0 until minOf(idLength(bytes, offset), bytes.size - offset)) value = (value shl 8) or (bytes[offset + i].toLong() and 0xff)
        return value
    }

    private fun idLength(bytes: ByteArray, offset: Int): Int {
        val first = bytes[offset].toInt() and 0xff
        return when { first and 0x80 != 0 -> 1; first and 0x40 != 0 -> 2; first and 0x20 != 0 -> 3; else -> 4 }
    }

    private fun readVint(bytes: ByteArray, offset: Int): Pair<Long, Int>? {
        if (offset >= bytes.size) return null
        val first = bytes[offset].toInt() and 0xff
        var mask = 0x80
        var length = 1
        while (length <= 8 && first and mask == 0) { mask = mask shr 1; length++ }
        if (length > 8 || offset + length > bytes.size) return null
        var value = (first and (mask - 1)).toLong()
        for (i in 1 until length) value = (value shl 8) or (bytes[offset + i].toLong() and 0xff)
        // 全 1 表示未知长度，允许流式 Segment 延伸到文件末尾。
        if (value == (1L shl (7 * length)) - 1) value = 1L shl 56
        return value to length
    }
}
