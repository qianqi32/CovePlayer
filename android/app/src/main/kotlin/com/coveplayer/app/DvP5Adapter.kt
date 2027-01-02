// Adapted from PrismPlayer v0.15.128, GPL-3.0-or-later.
package com.coveplayer.app

import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.Surface
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.mediacodec.MediaCodecAdapter
import java.io.IOException
import java.util.Locale
import androidx.media3.common.C

@UnstableApi
internal class DvP5Adapter {
    var enabled = false
    var failure: (() -> Unit)? = null
    val tracker by lazy { DolbyVisionRpuParser.RpuTracker() }
    @Volatile var surface: DvP5RpuSurface? = null
        private set

    fun unsupported(tracks: androidx.media3.common.Tracks) = tracks.groups.any { group ->
                    group.type == C.TRACK_TYPE_VIDEO && (0 until group.length).any { index ->
                        group.isTrackSelected(index) && group.getTrackFormat(index).codecs
                            ?.lowercase(Locale.ROOT)?.let { it.startsWith("dvhe.05") || it.startsWith("dvh1.05") } == true &&
                            group.getTrackFormat(index).let { format ->
                                format.drmInitData == null && !eligible(format) && !DoviBridge.supportsStream(5,
                                    format.codecs?.split('.')?.getOrNull(2)?.toIntOrNull(),
                                    format.width, format.height, format.frameRate)
                            }
                    }
                }
    fun eligible(format: Format): Boolean = enabled && format.drmInitData == null &&
        format.codecs?.lowercase()?.let { it.startsWith("dvhe.05") || it.startsWith("dvh1.05") } == true &&
        !DoviBridge.canPlayDolbyVisionP5() && supported(Build.VERSION.SDK_INT) { DvP5RpuSurface.isSupported() }

    companion object {
        fun supported(sdk: Int, probe: () -> Boolean) = sdk >= 29 && runCatching(probe).getOrDefault(false)
    }

    fun wrap(base: MediaCodecAdapter.Factory) = MediaCodecAdapter.Factory { cfg ->
        val fmt = cfg.format
        if (!eligible(fmt)) return@Factory base.createAdapter(cfg)
        if (cfg.crypto != null || cfg.codecInfo.codecMimeType != MimeTypes.VIDEO_H265) throw IOException("P5 requires HEVC")
        val handler = Handler(Looper.getMainLooper())
        val output = cfg.surface ?: throw IOException("Missing P5 surface")
        val bridge = try {
            DvP5RpuSurface(output) { handler.post { failure?.invoke() } }
        } catch (e: Throwable) {
            throw IOException("P5 GL initialization failed", e)
        }
        try {
            val mf = cfg.mediaFormat
            mf.setString(MediaFormat.KEY_MIME, MimeTypes.VIDEO_H265)
            mf.setInteger(MediaFormat.KEY_PROFILE, MediaCodecInfo.CodecProfileLevel.HEVCProfileMain10)
            if (Build.VERSION.SDK_INT >= 29) {
                for (key in listOf("level","color-transfer-request","hdr-static-info","hdr10-plus-info")) {
                    if (mf.containsKey(key)) mf.removeKey(key)
                }
            }
            val codec = base.createAdapter(MediaCodecAdapter.Configuration.createForVideoDecoding(
                cfg.codecInfo, mf, fmt, bridge.inputSurface(), null))
            surface = bridge
            val recoveryGate = DolbyVisionRpuParser.P5RecoveryGate()
            fun mappingFor(pts: Long): DolbyVisionRpuParser.ParsedRpu? {
                val rpu = tracker.consumeForPresentationTime(pts)
                return when (val decision = recoveryGate.evaluate(rpu, tracker.consecutiveMisses)) {
                    is DolbyVisionRpuParser.P5RecoveryGate.Decision.Present -> decision.rpu
                    is DolbyVisionRpuParser.P5RecoveryGate.Decision.Suppress -> {
                        decision.scheduleToken?.let { token ->
                            handler.postDelayed({
                                if (surface === bridge && recoveryGate.shouldFire(token)) failure?.invoke()
                            }, 350)
                        }
                        null
                    }
                }
            }
            val ptsByIndex = LongArray(128)
            object : MediaCodecAdapter by codec {
                override fun dequeueOutputBufferIndex(bufferInfo: android.media.MediaCodec.BufferInfo): Int {
                    val idx = codec.dequeueOutputBufferIndex(bufferInfo)
                    if (idx in ptsByIndex.indices) {
                        ptsByIndex[idx] = bufferInfo.presentationTimeUs
                    }
                    return idx
                }

                override fun releaseOutputBuffer(index: Int, renderTimeStampNs: Long) {
                    val pts = if (index in ptsByIndex.indices) ptsByIndex[index] else -1L
                    val rpu = mappingFor(pts)
                    if (rpu == null) return codec.releaseOutputBuffer(index, false)
                    bridge.onFrameReleased(renderTimeStampNs, rpu)
                    codec.releaseOutputBuffer(index, renderTimeStampNs)
                }

                override fun releaseOutputBuffer(index: Int, render: Boolean) {
                    if (render) {
                        val pts = if (index in ptsByIndex.indices) ptsByIndex[index] else -1L
                        val rpu = mappingFor(pts)
                        if (rpu == null) return codec.releaseOutputBuffer(index, false)
                        bridge.onFrameReleased(0L, rpu)
                    }
                    codec.releaseOutputBuffer(index, render)
                }

                override fun flush() {
                    recoveryGate.onFlush()

                    tracker.clearQueueOnSeek()
                    bridge.clearPendingFrames()
                    codec.flush()
                }

                override fun setOutputSurface(surface: Surface) = bridge.redirect(surface)
                override fun detachOutputSurface() = bridge.redirect(null)
                override fun release() {
                    try {
                        codec.release()
                    } finally {
                        recoveryGate.cancel()
                        if (surface === bridge) surface = null
                        bridge.close()
                        tracker.reset()
                    }
                }
            }
        } catch (e: Throwable) {
            bridge.close()
            throw e
        }
    }
}
