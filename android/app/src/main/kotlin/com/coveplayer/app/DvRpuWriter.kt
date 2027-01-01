package com.coveplayer.app

import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.pow
import kotlin.math.roundToInt

// Profile 8 的映射参数和位流布局参考 quietvoid/dovi_tool 2.1.2 (MIT)。
internal class DvRpuWriter(private val hlg: Boolean, staticInfo: ByteArray?) {
    private val static = staticInfo?.takeIf { it.size == 25 && it[0].toInt() == 0 }
        ?.let { ByteBuffer.wrap(it).order(ByteOrder.LITTLE_ENDIAN) }
    private fun field(offset: Int) = static?.getShort(offset)?.toInt()?.and(65535) ?: 0
    private val masteringMax = field(17).takeIf { it in 1..10000 } ?: 1000
    private val masteringMin = field(19).takeIf { it <= 10000 } ?: 0
    private val maxCll = field(21).takeIf { it <= 10000 } ?: 0
    private val maxFall = field(23).takeIf { it <= 10000 } ?: 0
    private val minPq = if (hlg) 62 else pq(masteringMin / 10000.0)
    private val maxPq = if (hlg) 3079 else pq(masteringMax.toDouble())
    private val bytes = ByteArray(1024)
    private var bits = 0

    private fun pq(nits: Double): Int {
        val x = (nits / 10000.0).pow(2610.0 / 16384)
        return (4095 * ((3424 + 2413 * 32 * x) / (4096 + 2392 * 32 * x)).pow(2523.0 / 32)).roundToInt()
    }

    private fun put(value: Int, width: Int) {
        for (n in width - 1 downTo 0) {
            val index = bits / 8
            if (bits % 8 == 0) bytes[index] = 0
            val bit = (value ushr n) and 1
            bytes[index] = (bytes[index].toInt() or (bit shl (7 - bits % 8))).toByte()
            bits++
        }
    }

    private fun ue(value: Int) = put(value + 1, 63 - 2 * Integer.numberOfLeadingZeros(value + 1))
    private fun align() = put(0, (8 - bits % 8) % 8)
    private fun coefficient(integer: Int, fraction: Int) {
        ue(if (integer > 0) 2 * integer - 1 else -2 * integer)
        put(fraction, 23)
    }

    private fun mapping() {
        repeat(3) { ue(0) }
        if (hlg) {
            ue(7)
            for (v in PIVOTS) put(v, 10)
        }
        repeat(if (hlg) 2 else 3) { ue(0); put(0, 10); put(1023, 10) }
        ue(0); ue(0)
        if (!hlg) {
            repeat(3) {
                ue(0); ue(0); put(0, 1)
                coefficient(0, 0); coefficient(1, 0)
            }
            return
        }
        for (i in POLY.indices step 6) {
            ue(0); ue(1)
            for (j in i until i + 6 step 2) coefficient(POLY[j], POLY[j + 1])
        }
        for (curve in CHROMA) {
            ue(1); put(2, 2)
            for (j in curve.indices step 2) coefficient(curve[j], curve[j + 1])
        }
    }

    fun generate(refresh: Boolean, peakTenths: Int?, averageTenths: Int?): ByteArray {
        bits = 0
        put(0x19, 8)
        put(2, 6); put(18, 11); put(1, 4); put(0, 4)
        put(0b1000, 4); ue(23); put(1, 2); put(0, 1)
        ue(2); ue(2); ue(4); put(0b00000110, 8)
        mapping()
        ue(0); ue(0); ue(if (refresh) 1 else 0)
        for (v in YCC_TO_RGB) put(v, 16)
        put(1 shl 24, 32); put(1 shl 27, 32); put(1 shl 27, 32)
        for (v in RGB_TO_LMS) put(v, 16)
        put(65535, 16); put(0, 16); put(0, 16); put(0, 32)
        put(12, 5); put(1, 6)
        put(minPq, 12); put(maxPq, 12); put(42, 10)

        // HDR10+ 单窗口的 MaxRGB 单位是 0.1 nit。静态片源只有全片亮度上限。
        val peak = (peakTenths?.let { pq(it / 10.0) } ?: if (maxCll > 0) pq(maxCll.toDouble()) else maxPq)
            .coerceIn(2081, 4095)
        val avg = (averageTenths?.let { pq(it / 10.0) } ?: if (maxFall > 0) pq(maxFall.toDouble()) else 1229)
            .coerceIn(1229, peak - 1)
        ue(3); align()
        ue(5); put(1, 8); put(minPq.coerceAtMost(12), 12); put(peak, 12); put(avg, 12); put(0, 4)
        ue(7); put(5, 8); repeat(4) { put(0, 13) }; put(0, 4)
        ue(8); put(6, 8); put(masteringMax, 16); put(masteringMin, 16); put(maxCll, 16); put(maxFall, 16)
        ue(3); align()
        ue(1); put(9, 8); put(if (field(1) in 33500..34500) 0 else 2, 8)
        ue(4); put(11, 8); put(0x01100000, 32)
        ue(2); put(254, 8); put(2, 16)
        align()
        var crc = -1
        for (i in 1 until bits / 8) {
            crc = crc xor (bytes[i].toInt() shl 24)
            repeat(8) { crc = (crc shl 1) xor (if (crc < 0) 0x04c11db7 else 0) }
        }
        put(crc, 32); put(0x80, 8)
        val nal = ByteBuffer.allocate(6 + bits / 8 * 3 / 2)
        nal.putInt(1).put(0x7c).put(1)
        var zeros = 0
        for (i in 0 until bits / 8) {
            val value = bytes[i].toInt() and 255
            if (zeros == 2 && value < 4) { nal.put(3); zeros = 0 }
            nal.put(bytes[i])
            zeros = if (value == 0) zeros + 1 else 0
        }
        return nal.array().copyOf(nal.position())
    }

    private companion object {
        val YCC_TO_RGB = intArrayOf(9574, 0, 13802, 9574, -1540, -5348, 9574, 17610, 0)
        val RGB_TO_LMS = intArrayOf(7222, 8771, 390, 2654, 12430, 1300, 0, 422, 15962)
        val PIVOTS = intArrayOf(63, 69, 230, 256, 256, 37, 16, 8, 7)
        // P8.4 的二次多项式和三阶 MMR。每对数字为有符号整数和 23 位小数。
        val POLY = intArrayOf(
            -1, 7978928, 1, 8332855, -3, 4889184,
            -1, 8269552, 1, 5186604, -2, 3909327,
            0, 1317527, 0, 5338528, -1, 7440486,
            0, 2119979, 0, 2065496, 0, 2288524,
            0, 7982780, -2, 5409990, 1, 1585336,
            6, 3460436, -14, 3197328, 8, 615464,
            13, 3921968, -30, 6820672, 16, 5546752,
            28, 1947392, -62, 1244640, 34, 6094272,
        )
        val CHROMA = arrayOf(intArrayOf(1, 1150183,
            -1, 87355, -2, 6228986, -5, 642500, 2, 1023296, 5, 6569512, 9, 5128216, -12, 4317296,
            -1, 8299905, -1, 5819931, 3, 2324124, -1, 7273546, -5, 1562484, -12, 3679480, 18, 6357360,
            -1, 8172981, 0, 3261951, -2, 5970055, 0, 927142, 2, 3525840, 7, 5110348, -19, 6236848,
        ), intArrayOf(-2, 6266112,
            4, 193104, 0, 5369128, 5, 2553116, -2, 8009648, -8, 2772020, -1, 3122453, 1, 2961581,
            -4, 6769788, -1, 2565605, -6, 7864496, 1, 4777288, 12, 649616, 0, 7036536, -4, 1666406,
            1, 406265, 0, 2901521, 2, 2680224, -1, 146340, -8, 1008052, -1, 4366810, 4, 5080852,
        ))
    }
}
