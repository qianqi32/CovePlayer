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
        executor.submit { runCatching { extract(url, headers, cancelled, register) } }

    private fun extract(url: String, headers: Map<String, String>, cancelled: AtomicBoolean, register: (String, ByteArray) -> Unit) {
        if (cancelled.get()) return
        val header = requestRange(url, headers, 0, HEADER_BYTES - 1) ?: return
        val attachments = locateAttachments(header) ?: return
        if (attachments.length <= 0 || attachments.length > MAX_TOTAL_BYTES) return
        val block = if (attachments.start >= header.size || attachments.start + attachments.length > header.size) {
            requestRange(url, headers, attachments.start, attachments.start + attachments.length - 1) ?: return
        } else header.copyOfRange(attachments.start.toInt(), (attachments.start + attachments.length).toInt())
        var total = 0L
        var count = 0
        for (font in parseFonts(block, attachments.start)) {
            if (cancelled.get() || count >= MAX_FONTS || total >= MAX_TOTAL_BYTES) return
            if (font.length <= 0 || font.length > MAX_TOTAL_BYTES - total || !isFont(font.name, font.mime)) continue
            val bytes = requestRange(url, headers, font.start, font.start + font.length - 1) ?: continue
            if (bytes.size.toLong() != font.length) continue
            if (cancelled.get()) return
            register(font.name, bytes)
            total += bytes.size
            count++
        }
    }

    private fun requestRange(url: String, headers: Map<String, String>, start: Long, end: Long): ByteArray? {
        val connection = (URL(url).openConnection() as? HttpURLConnection) ?: return null
        return try {
            connection.requestMethod = "GET"
            connection.setRequestProperty("Range", "bytes=$start-$end")
            connection.setRequestProperty("Accept-Encoding", "identity")
            headers.forEach { (key, value) -> connection.setRequestProperty(key, value) }
            connection.connectTimeout = 8_000
            connection.readTimeout = 12_000
            connection.connect()
            // 服务器不支持 Range 时绝不能退化成下载整部影片。
            if (connection.responseCode != HttpURLConnection.HTTP_PARTIAL) return null
            connection.inputStream.use { input ->
                val output = ByteArrayOutputStream((end - start + 1).coerceAtMost(Int.MAX_VALUE.toLong()).toInt())
                val buffer = ByteArray(32 * 1024)
                while (true) {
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

    private fun locateAttachments(bytes: ByteArray): Block? {
        var index = 0
        while (index + 4 < bytes.size) {
            if (readId(bytes, index) == ATTACHMENTS_ID) {
                val size = readVint(bytes, index + idLength(bytes, index)) ?: return null
                val dataStart = index + idLength(bytes, index) + size.second
                return Block(dataStart.toLong(), size.first)
            }
            index++
        }
        return null
    }

    private fun parseFonts(bytes: ByteArray, absoluteStart: Long): List<FontRange> {
        val result = mutableListOf<FontRange>()
        var index = 0
        while (index + 4 < bytes.size) {
            if (readId(bytes, index) != ATTACHED_FILE_ID) { index++; continue }
            val size = readVint(bytes, index + idLength(bytes, index)) ?: break
            val start = index + idLength(bytes, index) + size.second
            val end = (start + size.first).coerceAtMost(bytes.size.toLong()).toInt()
            var cursor = start
            var name = "font-$index.ttf"
            var mime: String? = null
            var dataStart = -1L
            var dataLength = 0L
            while (cursor + 2 < end) {
                val id = readId(bytes, cursor)
                val idLen = idLength(bytes, cursor)
                val child = readVint(bytes, cursor + idLen) ?: break
                val valueStart = cursor + idLen + child.second
                val valueEnd = (valueStart + child.first).coerceAtMost(end.toLong()).toInt()
                when (id) {
                    FILE_NAME_ID -> name = bytes.copyOfRange(valueStart, valueEnd).toString(Charsets.UTF_8)
                    FILE_MIME_ID -> mime = bytes.copyOfRange(valueStart, valueEnd).toString(Charsets.UTF_8)
                    FILE_DATA_ID -> { dataStart = absoluteStart + valueStart; dataLength = child.first }
                }
                cursor = valueEnd
            }
            if (dataStart >= 0) result += FontRange(name, mime, dataStart, dataLength)
            index = end
        }
        return result
    }

    private fun isFont(name: String, mime: String?): Boolean {
        val lower = name.lowercase()
        return mime?.lowercase()?.let { it.contains("font") || it == "application/octet-stream" } == true ||
            listOf(".ttf", ".otf", ".ttc", ".pfb", ".woff", ".woff2").any(lower::endsWith)
    }

    private data class Block(val start: Long, val length: Long)

    private fun readId(bytes: ByteArray, offset: Int): Long {
        var value = 0L
        for (i in 0 until minOf(4, bytes.size - offset)) value = (value shl 8) or (bytes[offset + i].toLong() and 0xff)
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
        return value to length
    }
}
