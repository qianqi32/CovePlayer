package com.coveplayer.app

import java.nio.ByteBuffer

// 只处理 HEVC 图像之前的注册用户数据，解析时去防竞争字节，透传时不改原包。
internal class HdrSei {
    var type: String? = null
        private set
    var peak: Int? = null
        private set
    var average: Int? = null
        private set
    var vividMin: Int? = null
        private set
    var picture = false
        private set
    var hasRpu = false
        private set
    private val rbsp = ByteArray(65536)
    private var offset = 0
    private var start = -1
    private var end = 0
    private var shared = false

    private fun read(width: Int): Int {
        var value = 0
        repeat(width) {
            value = (value shl 1) or ((rbsp[offset / 8].toInt() ushr (7 - offset % 8)) and 1)
            offset++
        }
        return value
    }

    private fun parse(p: Int, size: Int) {
        if (size < 6) return
        offset = p * 8
        when (read(8)) {
            0x26 -> {
                if (read(16) != 4 || read(16) != 5) return
                type = "HDR Vivid"
                if (read(8) !in 1..7 || size < 13) return
                val min = read(12)
                val avg = read(12)
                read(12) // MaxRGB 方差
                val max = read(12)
                if (min > avg || avg > max) return
                vividMin = min
                average = avg
                peak = max
            }
            0xb5 -> {
                if (read(16) != 0x3c || read(16) != 1 || read(8) != 4) return
                type = "HDR10+"
                if (size < 20 || read(8) !in 0..1 || read(2) != 1) return
                read(27)
                if (read(1) != 0) return
                val max = maxOf(read(17), read(17), read(17))
                val avg = read(17)
                if (max > 100000 || avg > max) return
                peak = max
                average = avg
            }
        }
    }

    fun inspect(data: ByteBuffer) {
        type = null
        average = null
        peak = null
        vividMin = null
        picture = false
        hasRpu = false
        shared = false
        start = -1
        val limit = minOf(data.limit(), data.position() + rbsp.size)
        fun code(pos: Int): Boolean = data.get(pos).toInt() == 0 && data.get(pos + 1).toInt() == 0 &&
            data.get(pos + 2).toInt() == 1
        var i = data.position()
        while (i + 5 <= limit) {
            if (!code(i)) { i++; continue }
            val nalStart = if (i > data.position() && data.get(i - 1).toInt() == 0) i - 1 else i
            val nal = (data.get(i + 3).toInt() ushr 1) and 63
            i += 5
            if (nal <= 31) { picture = true; break }
            if (nal == 62) hasRpu = true
            if (nal != 39) continue
            var n = 0
            var zeros = 0
            while (i + 3 <= limit && !code(i)) {
                val b = data.get(i++).toInt() and 255
                if (zeros == 2 && b == 3) { zeros = 0; continue }
                rbsp[n++] = b.toByte()
                zeros = if (b == 0) zeros + 1 else 0
            }
            var p = 0
            var count = 0
            while (p + 2 <= n && (rbsp[p].toInt() and 255) != 128) {
                var payload = 0
                while (p < n && rbsp[p].toInt() == -1) { payload += 255; p++ }
                if (p >= n) break
                payload += rbsp[p++].toInt() and 255
                var size = 0
                while (p < n && rbsp[p].toInt() == -1) { size += 255; p++ }
                if (p >= n) break
                size += rbsp[p++].toInt() and 255
                if (p + size > n) break
                count++
                if (payload == 4) {
                    if (type == null) {
                        parse(p, size)
                        if (type != null) {
                            start = nalStart
                            end = if (i > 0 && data.get(i - 1).toInt() == 0) i - 1 else i
                        }
                    } else shared = true
                }
                p += size
            }
            if (start == nalStart && count != 1) shared = true
        }
    }

    // 组合 SEI 不可整段删除，交回原始 HDR 路径，避免丢失字幕或其他元数据。
    fun replace(data: ByteBuffer, rpu: ByteArray): Boolean {
        if (!picture || hasRpu || shared || data.isReadOnly) return false
        val removed = if (start < 0) 0 else end - start
        val oldEnd = data.limit()
        val newEnd = oldEnd - removed + rpu.size
        if (newEnd > data.capacity()) return false
        val view = data.duplicate()
        if (removed > 0) {
            view.position(start)
            val tail = view.slice()
            tail.position(removed)
            tail.compact()
        }
        view.limit(newEnd).position(newEnd - rpu.size)
        view.put(rpu)
        data.limit(newEnd)
        return true
    }
}
