// Adapted from PrismPlayer v0.15.128, GPL-3.0-or-later.
package com.coveplayer.app

import android.util.LongSparseArray
import java.nio.ByteBuffer
import java.util.concurrent.atomic.AtomicLong
import kotlin.math.abs
import kotlin.math.pow

/**
 * Pure-Kotlin Dolby Vision Profile 5 RPU (HEVC NAL type 62) parser & per-frame PTS tracker.
 *
 * Parses:
 * - rpu_data_header (bit depth, coefficient fixed/float format, vdr_rpu_id reuse)
 * - rpu_data_mapping (full per-segment piecewise polynomial up to order 2 + MMR up to order 3)
 * - vdr_dm_data (ycc_to_rgb matrix & offsets, rgb_to_lms matrix composed with HPE LMS->BT.2020,
 *   source_max_pq)
 * - CM v2.9 Level 1 extension block (per-scene max_pq for BT.2390 tone mapping)
 */
internal object DolbyVisionRpuParser {

    private const val RPU_PREFIX: Int = 0x19
    private const val RPU_FINAL_BYTE: Int = 0x80

    private val CRC32_MPEG2_TABLE = IntArray(256) { i ->
        var crc = i shl 24
        repeat(8) {
            crc = if ((crc and Int.MIN_VALUE) != 0) (crc shl 1) xor 0x04C11DB7 else crc shl 1
        }
        crc
    }

    // Dolby Vision always outputs BT.2020-referred HPE LMS after rgb_to_lms_coef;
    // multiplying this inverse HPE LMS->BT.2020 matrix by RPU's rgb_to_lms_coef yields
    // the exact linear-light conversion to BT.2020 RGB (matching libplacebo).
    private val DOVI_HPE_LMS_TO_BT2020 = floatArrayOf(
        3.0643968f, -2.1659612f, 0.10155741f,
        -0.6561313f, 1.7855694f, -0.12943951f,
        0.017360634f, -0.04724453f, 1.0298895f
    )

    // Default Profile 5 IPT-PQ-c2 -> LMS-PQ matrix & offsets (fallback before first RPU)
    private val DEFAULT_IPT_TO_LMS = floatArrayOf(
        1.0f, 0.097569f, 0.205226f,
        1.0f, -0.11388f, 0.133217f,
        1.0f, 0.032615f, -0.67689f
    )
    private val DEFAULT_IPT_OFFSET = floatArrayOf(0.0f, 0.5f, 0.5f)

    data class SegmentMapping(
        val isMmr: Boolean,
        // Polynomial coefficients: c0, c1, c2 (x^0, x^1, x^2)
        val polyC0: Float = 0f,
        val polyC1: Float = 1f,
        val polyC2: Float = 0f,
        // MMR: order 1..3, constant, and 3*7 = 21 coefficients
        val mmrOrder: Int = 0,
        val mmrConstant: Float = 0f,
        val mmrCoefs: FloatArray = EMPTY_MMR_COEFS
    ) {
        companion object {
            val EMPTY_MMR_COEFS = FloatArray(0)
            val IDENTITY = SegmentMapping(isMmr = false, polyC0 = 0f, polyC1 = 1f, polyC2 = 0f)
        }
    }

    data class ChannelMapping(
        val numSegments: Int, // 1..8
        val pivots: FloatArray, // size = numSegments + 1, normalized by 2^blBitDepth
        val segments: Array<SegmentMapping> // size = numSegments
    ) {
        companion object {
            fun identity(): ChannelMapping = ChannelMapping(
                numSegments = 1,
                pivots = floatArrayOf(0f, 1023f / 1024f),
                segments = arrayOf(SegmentMapping.IDENTITY)
            )
        }
    }

    data class RpuMappingSet(
        val channels: Array<ChannelMapping>,
        val blBitDepth: Int,
        val hash: Long
    )

    data class ParsedRpu(
        val channels: Array<ChannelMapping>, // length 3: I, P, T
        val blBitDepth: Int,
        val iptToLms: FloatArray, // 9 floats (row-major 3x3)
        val iptOffset: FloatArray, // 3 floats
        val lmsToBt2020: FloatArray, // 9 floats (row-major 3x3)
        val sceneMaxNits: Float, // >= 100f
        val fingerprint: Long,
        val signalEotf: Int = 65535,
        val sceneAvgNits: Float = -1f
    ) {
        companion object {
            val DEFAULT = ParsedRpu(
                channels = arrayOf(
                    ChannelMapping.identity(),
                    ChannelMapping.identity(),
                    ChannelMapping.identity()
                ),
                blBitDepth = 10,
                iptToLms = DEFAULT_IPT_TO_LMS.copyOf(),
                iptOffset = DEFAULT_IPT_OFFSET.copyOf(),
                lmsToBt2020 = DOVI_HPE_LMS_TO_BT2020.copyOf(),
                sceneMaxNits = 1000f,
                fingerprint = 1L,
                signalEotf = 65535,
                sceneAvgNits = -1f
            )

            // Static BT.2020 PQ base-layer mapping for DV Profile 7 (no NLQ/FEL dependency)
            val HDR10_BT2020_PQ = ParsedRpu(
                channels = arrayOf(
                    ChannelMapping.identity(),
                    ChannelMapping.identity(),
                    ChannelMapping.identity()
                ),
                blBitDepth = 10,
                iptToLms = floatArrayOf(
                    9574f / 8192f, 0f, 13802f / 8192f,
                    9574f / 8192f, -1540f / 8192f, -5348f / 8192f,
                    9574f / 8192f, 17610f / 8192f, 0f
                ),
                iptOffset = floatArrayOf(0.0625f, 0.5f, 0.5f),
                lmsToBt2020 = floatArrayOf(
                    1f, 0f, 0f,
                    0f, 1f, 0f,
                    0f, 0f, 1f
                ),
                sceneMaxNits = 1000f,
                fingerprint = 7001L,
                signalEotf = 65535,
                sceneAvgNits = -1f
            )
        }
    }

    /**
     * Stateful per-frame P5 recovery gate.
     * Suppresses default or repeatedly unmatched frames and arms a single cancellable
     * fallback token so transient seeks or rapid scrubs never trigger stale MPV switches.
     */
    class P5RecoveryGate(private val consecutiveMissThreshold: Int = 4) {
        sealed class Decision {
            data class Present(val rpu: ParsedRpu) : Decision()
            data class Suppress(val scheduleToken: Long?) : Decision()
        }

        private val generation = AtomicLong(0L)
        @Volatile
        private var fallbackPending = false

        fun evaluate(rpu: ParsedRpu, consecutiveMisses: Int): Decision {
            val missing = rpu === ParsedRpu.DEFAULT || consecutiveMisses >= consecutiveMissThreshold
            if (missing) {
                if (!fallbackPending) {
                    fallbackPending = true
                    return Decision.Suppress(generation.incrementAndGet())
                }
                return Decision.Suppress(null)
            }
            if (fallbackPending) {
                generation.incrementAndGet()
                fallbackPending = false
            }
            return Decision.Present(rpu)
        }

        fun shouldFire(token: Long): Boolean = generation.get() == token

        fun onFlush() {
            generation.incrementAndGet()
            fallbackPending = false
        }

        fun cancel() {
            generation.incrementAndGet()
            fallbackPending = false
        }
    }

    /**
     * Stateful per-stream RPU parser & PTS-aligned tracker.
     * Handles decode-order RPU reuse (vdr_rpu_id) and B-frame presentation reordering.
     */
    class RpuTracker {
        private val lock = Any()
        private val mappingById = HashMap<Int, RpuMappingSet>(8)
        private var lastDmIptToLms: FloatArray = DEFAULT_IPT_TO_LMS.copyOf()
        private var lastDmIptOffset: FloatArray = DEFAULT_IPT_OFFSET.copyOf()
        private var lastDmLmsToBt2020: FloatArray = DOVI_HPE_LMS_TO_BT2020.copyOf()
        private var lastSceneMaxNits: Float = 1000f
        private var lastSceneAvgNits: Float = -1f
        private var lastDmSignalEotf: Int = 65535
        private var lastPresented = ParsedRpu.DEFAULT
        var accessUnits = 0L
            private set
        var rpuNals = 0L
            private set
        var crcValid = 0L
            private set
        var consecutiveMisses = 0
            private set
        var misses = 0L
            private set
        var annexBHits = 0L
            private set
        var lengthPrefixHits = 0L
            private set
        var standardRbspHits = 0L
            private set
        var rawUnescapedHits = 0L
            private set
        var subsliceHits = 0L
            private set
        var trailingZeroTrimHits = 0L
            private set
        var extBlockPartialHits = 0L
            private set
        var rpuReuseHits = 0L
            private set
        private val rpuByPts = LongSparseArray<ParsedRpu>(64)

        @Volatile
        var parsedCount: Long = 0L
            private set

        @Volatile
        var lastPeakNits: Float = 1000f
            private set

        fun formatBranchSummary(): String = synchronized(lock) {
            "ab=$annexBHits lp=$lengthPrefixHits std=$standardRbspHits raw=$rawUnescapedHits " +
                "sub=$subsliceHits zt=$trailingZeroTrimHits ext=$extBlockPartialHits reuse=$rpuReuseHits"
        }

        fun reset() {
            synchronized(lock) {
                rpuByPts.clear()
                mappingById.clear()
                lastPresented = ParsedRpu.DEFAULT
                lastDmIptToLms = DEFAULT_IPT_TO_LMS
                lastDmIptOffset = DEFAULT_IPT_OFFSET
                lastDmLmsToBt2020 = DOVI_HPE_LMS_TO_BT2020
                lastSceneMaxNits = 1000f
                lastSceneAvgNits = -1f
                lastDmSignalEotf = 65535
                accessUnits = 0L
                rpuNals = 0L
                crcValid = 0L
                consecutiveMisses = 0
                misses = 0L
                annexBHits = 0L
                lengthPrefixHits = 0L
                standardRbspHits = 0L
                rawUnescapedHits = 0L
                subsliceHits = 0L
                trailingZeroTrimHits = 0L
                extBlockPartialHits = 0L
                rpuReuseHits = 0L
                parsedCount = 0L
                lastPeakNits = 1000f
            }
        }

        fun clearQueueOnSeek() = reset()

        fun onAccessUnit(buffer: ByteBuffer?, presentationTimeUs: Long) {
            if (buffer == null) return
            val pos = buffer.position()
            val lim = buffer.limit()
            val len = lim - pos
            if (len < 12) return

            synchronized(lock) {
                accessUnits++
                val parsed = findAndParseLastRpuLocked(buffer, pos, lim) ?: return
                parsedCount++
                lastPeakNits = parsed.sceneMaxNits
                if (rpuByPts.size() >= 128) {
                    for (i in 0 until 32) {
                        rpuByPts.removeAt(0)
                    }
                }
                rpuByPts.put(presentationTimeUs, parsed)
            }
        }

        fun consumeForPresentationTime(ptsUs: Long): ParsedRpu {
            synchronized(lock) {
                val exact = rpuByPts.get(ptsUs)
                if (exact != null) {
                    rpuByPts.remove(ptsUs)
                    consecutiveMisses = 0
                    lastPresented = exact
                    return exact
                }
                consecutiveMisses++
                misses++
                return lastPresented
            }
        }

        /**
         * Scans backwards for Annex-B NAL unit type 62 (0x7C 0x01) and validates CRC + syntax.
         * Continues scanning if a false start-code pattern inside slice data fails validation.
         */
        private fun findAndParseLastRpuLocked(buf: ByteBuffer, startPos: Int, limit: Int): ParsedRpu? {
            var i = limit - 5
            while (i >= startPos) {
                if (buf.get(i).toInt() == 0 &&
                    buf.get(i + 1).toInt() == 0 &&
                    buf.get(i + 2).toInt() == 1
                ) {
                    val nalHeader0 = buf.get(i + 3).toInt() and 0xFF
                    val nalType = (nalHeader0 ushr 1) and 0x3F
                    if (nalType == 62) {
                        val payloadStart = i + 5
                        var payloadEnd = limit
                        var k = payloadStart
                        while (k + 2 < limit) {
                            if (buf.get(k).toInt() == 0 &&
                                buf.get(k + 1).toInt() == 0 &&
                                (buf.get(k + 2).toInt() == 1 ||
                                    (k + 3 < limit && buf.get(k + 2).toInt() == 0 && buf.get(k + 3).toInt() == 1))
                            ) {
                                payloadEnd = k
                                break
                            }
                            k++
                        }
                        val size = payloadEnd - payloadStart
                        if (size in 10..65536) {
                            val out = ByteArray(size)
                            val savedPos = buf.position()
                            buf.position(payloadStart)
                            buf.get(out, 0, size)
                            buf.position(savedPos)
                            val parsed = parseRpuPayloadLocked(out)
                            if (parsed != null) {
                                annexBHits++
                                return parsed
                            }
                        }
                    }
                }
                i--
            }
            // Some extractors retain 4-byte big-endian HEVC sample lengths.
            var pos = startPos
            var found: ParsedRpu? = null
            while (pos <= limit - 6) {
                var length = 0
                repeat(4) { length = (length shl 8) or (buf.get(pos++).toInt() and 255) }
                if (length !in 2..(limit - pos)) break
                if ((buf.get(pos).toInt() and 0x7e) == 0x7c && length in 12..65538) {
                    val bytes = ByteArray(length - 2)
                    buf.duplicate().apply { position(pos + 2); get(bytes) }
                    parseRpuPayloadLocked(bytes)?.let { found = it }
                }
                pos += length
            }
            if (found != null) {
                lengthPrefixHits++
            }
            return found
        }

        private fun parseRpuPayloadLocked(rawNalBody: ByteArray): ParsedRpu? {
            rpuNals++
            val clean = stripEmulationPrevention(rawNalBody)
            parseRbsp(clean)?.let {
                standardRbspHits++
                return it
            }
            // Handle already unescaped payloads and concatenated/padded RPUs. Never
            // accept a guessed boundary without the prefix, terminator and matching CRC.
            if (clean.size != rawNalBody.size) {
                parseRbsp(rawNalBody)?.let {
                    rawUnescapedHits++
                    return it
                }
            }
            if (clean.size > 8192) return null
            var attempts = 0
            for (end in clean.lastIndex downTo 9) {
                if ((clean[end].toInt() and 255) != RPU_FINAL_BYTE) continue
                for (start in end - 9 downTo 0) {
                    if (clean[start].toInt() != RPU_PREFIX || ((clean[start + 1].toInt() and 0xFF) ushr 2) != 2) continue
                    if (start == 0 && end == clean.lastIndex) continue
                    if (++attempts > 16) return null
                    parseRbsp(clean.copyOfRange(start, end + 1))?.let {
                        subsliceHits++
                        return it
                    }
                }
            }
            return null
        }

        private fun parseRbsp(rbsp: ByteArray): ParsedRpu? {
            var end = rbsp.size
            while (end > 0 && rbsp[end - 1].toInt() == 0) end--
            val trimmedZeros = rbsp.size - end
            if (end < 10) return null
            if ((rbsp[0].toInt() and 0xFF) != RPU_PREFIX) return null
            if ((rbsp[end - 1].toInt() and 0xFF) != RPU_FINAL_BYTE) return null

            // Verify CRC-32/MPEG-2 over bytes [1 .. end-5)
            val dataEnd = end - 5
            val expectedCrc = ((rbsp[dataEnd].toInt() and 0xFF) shl 24) or
                ((rbsp[dataEnd + 1].toInt() and 0xFF) shl 16) or
                ((rbsp[dataEnd + 2].toInt() and 0xFF) shl 8) or
                (rbsp[dataEnd + 3].toInt() and 0xFF)
            val actualCrc = crc32Mpeg2(rbsp, 1, dataEnd)
            if (actualCrc != expectedCrc) return null
            crcValid++

            val br = BitReader(rbsp, 1, dataEnd)
            val rpuType = br.readBits(6)
            if (rpuType != 2) return null
            val rpuFormat = br.readBits(11)
            /* vdr_rpu_profile */ br.readBits(4)
            /* vdr_rpu_level */ br.readBits(4)
            val vdrSeqInfoPresent = br.readBits(1) == 1

            var coeffDataType = 0
            var coeffLog2Denom = 23
            var blBitDepth = 10
            var disableResidual = true

            if (vdrSeqInfoPresent) {
                /* chroma_resampling_explicit_filter_flag */ br.readBits(1)
                coeffDataType = br.readBits(2)
                if (coeffDataType == 0) {
                    coeffLog2Denom = br.readUe().also { if (it !in 0..32) return null }
                }
                /* vdr_rpu_normalized_idc */ br.readBits(2)
                /* bl_video_full_range_flag */ br.readBits(1)
                if ((rpuFormat and 0x700) == 0) {
                    blBitDepth = (br.readUe() + 8).coerceIn(8, 16)
                    /* el_bit_depth_minus8 (includes ext_mapping_idc) */ br.readUe()
                    /* vdr_bit_depth_minus8 */ br.readUe()
                    /* spatial_resampling_filter_flag */ br.readBits(1)
                    /* reserved_zero_3bits */ br.readBits(3)
                    /* el_spatial_resampling_filter_flag */ br.readBits(1)
                    disableResidual = br.readBits(1) == 1
                }
            }

            val dmPresent = br.readBits(1) == 1
            val usePrevRpu = br.readBits(1) == 1

            var newId: Int? = null
            val mappingSet: RpuMappingSet = if (usePrevRpu) {
                val prevId = br.readUe()
                mappingById[prevId] ?: return null
            } else {
                val parsedMap = parseMappingData(br, rpuFormat, blBitDepth, coeffDataType, coeffLog2Denom, disableResidual)
                    ?: return null
                newId = parsedMap.first
                parsedMap.second
            }

            var iptToLms = lastDmIptToLms
            var iptOffset = lastDmIptOffset
            var lmsToBt2020 = lastDmLmsToBt2020
            var sceneMaxNits = lastSceneMaxNits
            var sceneAvgNits = lastSceneAvgNits
            var signalEotf = lastDmSignalEotf
            var extPartial = false

            if (dmPresent && br.bitsLeft() >= 64) {
                /* affected_dm_metadata_id */ br.readUe()
                /* current_dm_metadata_id */ br.readUe()
                /* scene_refresh_flag */ br.readUe()

                val yccMat = FloatArray(9) { br.readSignedBits(16) / 8192f }
                if (abs(yccMat[0]) < 1e-4f && abs(yccMat[4]) < 1e-4f && abs(yccMat[8]) < 1e-4f) return null
                val yccOff = FloatArray(3) { (br.readBitsLong(32).toDouble() / 268435456.0).toFloat() }
                val rgb2Lms = FloatArray(9) { br.readSignedBits(16) / 16384f }
                // Compose HPE LMS->BT.2020 with RPU's rgb_to_lms_coef (matching libplacebo):
                // - For P5: rgb_to_lms_coef removes c2 crosstalk -> HPE LMS -> BT.2020 RGB
                // - For P8: rgb_to_lms_coef is BT.2020->HPE LMS, product cancels to Identity
                val composedLmsToBt2020 = mul3x3(DOVI_HPE_LMS_TO_BT2020, rgb2Lms)

                val parsedSignalEotf = br.readBits(16)
                /* signal_eotf_param0 */ br.readBits(16)
                /* signal_eotf_param1 */ br.readBits(16)
                /* signal_eotf_param2 */ br.readBitsLong(32)
                /* signal_bit_depth */ br.readBits(5)
                /* signal_color_space */ br.readBits(2)
                /* signal_chroma_format */ br.readBits(2)
                /* signal_full_range_flag */ br.readBits(2)
                /* source_min_pq */ br.readBits(12)
                val sourceMaxPq = br.readBits(12)
                /* source_diagonal */ br.readBits(10)

                var peakNits = pq12ToNits(sourceMaxPq).coerceIn(100f, 10000f)
                var avgNits = -1f

                if (br.overflow) return null
                // Optional L1 metadata must not invalidate the core color mapping.
                val ext = BitReader(rbsp, 1, dataEnd)
                ext.skipBits(br.bitPos - 8)
                if (ext.bitsLeft() > 0) {
                    val rawNumExtBlocks = ext.readUe()
                    if (ext.overflow || rawNumExtBlocks > 64) extPartial = true
                    val numExtBlocks = rawNumExtBlocks.coerceIn(0, 64)
                    ext.byteAlign()
                    if (ext.overflow) extPartial = true
                    for (b in 0 until numExtBlocks) {
                        if (ext.bitsLeft() < 16) {
                            extPartial = true
                            break
                        }
                        val extLenBytes = ext.readUe().coerceIn(0, 512)
                        val extLevel = ext.readBits(8)
                        val blockStartBit = ext.bitPos
                        val blockBits = extLenBytes * 8
                        if (ext.overflow || blockBits > ext.bitsLeft()) {
                            extPartial = true
                            break
                        }
                        if (extLevel == 1 && extLenBytes >= 5 && ext.bitsLeft() >= 36) {
                            /* min_pq */ ext.readBits(12)
                            val l1MaxPq = ext.readBits(12)
                            val l1AvgPq = ext.readBits(12)
                            val l1Nits = pq12ToNits(l1MaxPq)
                            if (l1Nits >= 100f) {
                                peakNits = l1Nits.coerceIn(100f, 10000f)
                            }
                            if (l1AvgPq > 0) {
                                val a = pq12ToNits(l1AvgPq)
                                if (a in 0.05f..10000f) {
                                    avgNits = a
                                }
                            }
                        }
                        val consumed = ext.bitPos - blockStartBit
                        val rem = blockBits - consumed
                        if (rem > 0) ext.skipBits(rem)
                    }
                    if (ext.overflow) extPartial = true
                }

                iptToLms = yccMat
                iptOffset = yccOff
                lmsToBt2020 = composedLmsToBt2020
                sceneMaxNits = peakNits
                sceneAvgNits = avgNits
                signalEotf = parsedSignalEotf
                if (br.overflow) return null
                lastDmIptToLms = yccMat
                lastDmIptOffset = yccOff
                lastDmLmsToBt2020 = composedLmsToBt2020
                lastSceneMaxNits = peakNits
                lastSceneAvgNits = avgNits
                lastDmSignalEotf = parsedSignalEotf
            }

            if (br.overflow) return null

            if (trimmedZeros > 0) trailingZeroTrimHits++
            if (extPartial) extBlockPartialHits++
            if (usePrevRpu) rpuReuseHits++

            newId?.let { mappingById[it] = mappingSet }
            var fp = mappingSet.hash
            fp = fp * 31L + mappingSet.blBitDepth
            for (v in iptToLms) fp = fp * 31L + java.lang.Float.floatToIntBits(v)
            for (v in iptOffset) fp = fp * 31L + java.lang.Float.floatToIntBits(v)
            for (v in lmsToBt2020) fp = fp * 31L + java.lang.Float.floatToIntBits(v)
            val qPeak = (sceneMaxNits / 5f).toInt()
            val qAvg = if (sceneAvgNits > 0f) (sceneAvgNits / 5f).toInt() else -1
            fp = fp * 31L + qPeak
            fp = fp * 31L + qAvg

            return ParsedRpu(
                channels = mappingSet.channels,
                blBitDepth = mappingSet.blBitDepth,
                iptToLms = iptToLms,
                iptOffset = iptOffset,
                lmsToBt2020 = lmsToBt2020,
                sceneMaxNits = sceneMaxNits,
                fingerprint = fp,
                signalEotf = signalEotf,
                sceneAvgNits = sceneAvgNits
            )
        }

        private fun parseMappingData(
            br: BitReader,
            rpuFormat: Int,
            blBitDepth: Int,
            coeffDataType: Int,
            coeffLog2Denom: Int,
            disableResidual: Boolean
        ): Pair<Int, RpuMappingSet>? {
            val vdrRpuId = br.readUe()
            /* mapping_color_space */ br.readUe()
            /* mapping_chroma_format_idc */ br.readUe()

            val pivotScale = (1 shl blBitDepth).toFloat()
            val channelPivots = Array(3) { FloatArray(0) }
            for (c in 0 until 3) {
                val numPivots = (br.readUe() + 2).coerceIn(2, 9)
                val piv = FloatArray(numPivots)
                var acc = 0
                for (i in 0 until numPivots) {
                    acc += br.readBits(blBitDepth)
                    piv[i] = (acc / pivotScale).coerceIn(0f, 1f)
                }
                channelPivots[c] = piv
            }

            if ((rpuFormat and 0x700) == 0 && !disableResidual) {
                return null
            }

            val numX = br.readUe()
            val numY = br.readUe()
            if (numX !in 0..65534 || numY !in 0..65534) return null

            val denomScale = (1L shl coeffLog2Denom).toDouble()
            fun readCoef(): Float {
                return if (coeffDataType == 0) {
                    val intPart = br.readSe()
                    val fracPart = if (coeffLog2Denom > 0) br.readBitsLong(coeffLog2Denom) else 0L
                    (intPart.toDouble() + fracPart.toDouble() / denomScale).toFloat()
                } else {
                    java.lang.Float.intBitsToFloat(br.readBitsLong(32).toInt())
                }
            }

            var hash = 17L
            val channels = Array(3) { c ->
                val pivots = channelPivots[c]
                val segCount = (pivots.size - 1).coerceIn(1, 8)
                for (p in pivots) hash = hash * 31L + java.lang.Float.floatToIntBits(p)

                val segments = Array(segCount) {
                    val mappingIdc = br.readUe()
                    if (mappingIdc == 0) {
                        val polyOrder = (br.readUe() + 1).coerceIn(1, 2)
                        var linearInterp = false
                        if (polyOrder == 1) {
                            linearInterp = br.readBits(1) == 1
                        }
                        if (linearInterp) {
                            // Rarely used linear_interp_flag path: bail cleanly instead of misaligning bitstream
                            return null
                        }
                        val c0 = readCoef()
                        val c1 = readCoef()
                        val c2 = if (polyOrder >= 2) readCoef() else 0f
                        hash = hash * 31L + java.lang.Float.floatToIntBits(c0)
                        hash = hash * 31L + java.lang.Float.floatToIntBits(c1)
                        hash = hash * 31L + java.lang.Float.floatToIntBits(c2)
                        SegmentMapping(isMmr = false, polyC0 = c0, polyC1 = c1, polyC2 = c2)
                    } else if (mappingIdc == 1) {
                        val mmrOrder = (br.readBits(2) + 1).coerceIn(1, 3)
                        val mmrConst = readCoef()
                        hash = hash * 31L + mmrOrder
                        hash = hash * 31L + java.lang.Float.floatToIntBits(mmrConst)
                        val mmrCoefs = FloatArray(21)
                        for (o in 0 until mmrOrder) {
                            for (j in 0 until 7) {
                                val v = readCoef()
                                mmrCoefs[o * 7 + j] = v
                                hash = hash * 31L + java.lang.Float.floatToIntBits(v)
                            }
                        }
                        SegmentMapping(
                            isMmr = true,
                            mmrOrder = mmrOrder,
                            mmrConstant = mmrConst,
                            mmrCoefs = mmrCoefs
                        )
                    } else {
                        return null
                    }
                }

                ChannelMapping(
                    numSegments = segCount,
                    pivots = pivots,
                    segments = segments
                )
            }

            if (br.overflow) return null
            return vdrRpuId to RpuMappingSet(channels, blBitDepth, hash)
        }
    }

    private fun mul3x3(a: FloatArray, b: FloatArray): FloatArray {
        val out = FloatArray(9)
        for (r in 0 until 3) {
            val r3 = r * 3
            for (c in 0 until 3) {
                out[r3 + c] =
                    a[r3] * b[c] +
                    a[r3 + 1] * b[3 + c] +
                    a[r3 + 2] * b[6 + c]
            }
        }
        return out
    }

    private fun stripEmulationPrevention(src: ByteArray): ByteArray {
        val out = ByteArray(src.size)
        var dst = 0
        var zeros = 0
        for (b in src) {
            val ub = b.toInt() and 0xFF
            if (zeros == 2 && ub == 0x03) {
                zeros = 0
                continue
            }
            out[dst++] = b
            zeros = if (ub == 0) zeros + 1 else 0
        }
        return if (dst == src.size) out else out.copyOf(dst)
    }

    private fun crc32Mpeg2(data: ByteArray, start: Int, end: Int): Int {
        var crc = -1
        for (i in start until end) {
            val idx = ((crc ushr 24) xor (data[i].toInt() and 0xFF)) and 0xFF
            crc = (crc shl 8) xor CRC32_MPEG2_TABLE[idx]
        }
        return crc
    }

    private fun pq12ToNits(pq12: Int): Float {
        val x = (pq12.coerceIn(0, 4095) / 4095.0)
        if (x <= 0.0) return 0f
        val m1 = 2610.0 / 16384.0
        val m2 = 2523.0 / 32.0
        val c1 = 3424.0 / 4096.0
        val c2 = 2413.0 / 128.0
        val c3 = 2392.0 / 128.0
        val p = x.pow(1.0 / m2)
        val num = (p - c1).coerceAtLeast(0.0)
        val den = (c2 - c3 * p).coerceAtLeast(1e-9)
        return ((num / den).pow(1.0 / m1) * 10000.0).toFloat()
    }

    private class BitReader(
        private val data: ByteArray,
        startByte: Int,
        endByte: Int
    ) {
        var bitPos: Int = startByte * 8
            private set
        private val bitEnd: Int = endByte * 8
        var overflow: Boolean = false
            private set

        fun bitsLeft(): Int = (bitEnd - bitPos).coerceAtLeast(0)

        fun skipBits(count: Int) {
            bitPos += count
            if (bitPos > bitEnd) {
                bitPos = bitEnd
                overflow = true
            }
        }

        fun byteAlign() {
            val rem = bitPos and 7
            if (rem != 0) skipBits(8 - rem)
        }

        fun readBits(count: Int): Int = readBitsLong(count).toInt()

        fun readBitsLong(count: Int): Long {
            if (count <= 0) return 0L
            if (bitPos + count > bitEnd) {
                overflow = true
                bitPos = bitEnd
                return 0L
            }
            var res = 0L
            var remaining = count
            while (remaining > 0) {
                val byteIdx = bitPos ushr 3
                val bitOff = bitPos and 7
                val take = minOf(remaining, 8 - bitOff)
                val shift = 8 - bitOff - take
                val mask = (1 shl take) - 1
                val bits = (data[byteIdx].toInt() ushr shift) and mask
                res = (res shl take) or bits.toLong()
                bitPos += take
                remaining -= take
            }
            return res
        }

        fun readSignedBits(count: Int): Int {
            val u = readBits(count)
            val signBit = 1 shl (count - 1)
            return if ((u and signBit) != 0) u - (1 shl count) else u
        }

        fun readUe(): Int {
            var zeros = 0
            while (bitPos < bitEnd && readBits(1) == 0) {
                zeros++
                if (zeros > 30) {
                    overflow = true
                    return 0
                }
            }
            if (zeros == 0) return 0
            val suffix = readBits(zeros)
            return ((1 shl zeros) - 1) + suffix
        }

        fun readSe(): Int {
            val ue = readUe()
            return if ((ue and 1) == 1) (ue + 1) ushr 1 else -(ue ushr 1)
        }
    }
}
