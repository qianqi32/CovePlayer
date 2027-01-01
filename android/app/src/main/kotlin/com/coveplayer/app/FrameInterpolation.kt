package com.coveplayer.app

import android.app.ActivityManager
import android.content.Context
import android.os.Build
import android.os.PowerManager
import androidx.media3.common.Format
import androidx.media3.common.util.UnstableApi
import androidx.media3.decoder.VideoDecoderOutputBuffer
import java.nio.ByteBuffer
import kotlin.math.roundToInt

@UnstableApi
internal class FrameInterpolation(context: Context, blocked: String?, private val frameBudgetBytes: Int) {
    // 插帧的历史帧独立于解码输出池。
    private val frameCount = CoveFfmpegVideoRenderer.INTERPOLATED_OUTPUTS + 1
    private val appContext = context.applicationContext
    private val modelFile = RifeModel.file(context)
    private val power = context.getSystemService(PowerManager::class.java)
    private val memory = context.getSystemService(ActivityManager::class.java)
    private val disabled = blocked ?: when {
        !modelFile.isFile -> "model missing"
        memory.isLowRamDevice -> "low memory"
        else -> null
    }
    @Volatile var normalSpeed = true
    @Volatile var pip = false
    @Volatile var live = false
    @Volatile var status = disabled ?: "incompatible source"
        private set
    @Volatile var rendered = 0L
        private set
    val available get() = disabled == null

    fun eligible(format: Format): Boolean {
        if (!available || format.width !in 1..1920 || format.height !in 1..1080 ||
            format.frameRate > 30.1f || format.pixelWidthHeightRatio != 1f) return false
        val reason = blockedReason(format.width, format.height)
        if (reason != null) status = reason
        return reason == null
    }

    private fun blockedReason(width: Int, height: Int): String? = when {
        live -> "live"
        pip -> "PiP"
        !normalSpeed -> "speed"
        width !in 1..1920 || height !in 1..1080 -> "resolution"
        Build.VERSION.SDK_INT >= 29 && power.currentThermalStatus >= PowerManager.THERMAL_STATUS_MODERATE -> "thermal"
        power.isPowerSaveMode -> "power saver"
        !CoveFfmpegVideoRenderer.fitsFrames(width, height, frameCount, frameBudgetBytes) -> "low memory"
        else -> null
    }

    private var lastDisplayedMs = 0L
    fun displayed() {
        rendered++
        lastDisplayedMs = android.os.SystemClock.elapsedRealtime()
    }
    fun active() = rendered > 0 && !live && !pip && normalSpeed &&
        android.os.SystemClock.elapsedRealtime() - lastDisplayedMs < 500
    fun decoderFailed() { status = "decoder failed" }

    // 每个解码器持有独立的模型和前帧。离开会话时旧线程只能释放自己的张量。
    inner class Session : AutoCloseable {
        private var model: RifeModel? = null
        private var previous: ByteBuffer? = null
        private var pts = Long.MIN_VALUE
        private var w = 0
        private var h = 0
        private var stopped = false
        private val modelVersion = modelFile.lastModified()
        private val latencies = LongArray(20)
        private var samples = 0
        private var tier = if (Runtime.getRuntime().availableProcessors() >= 8) 2 else 1
        private var p95 = 0L

        fun reset() { pts = Long.MIN_VALUE }

        private fun stopForMemory() {
            status = "low memory"
            stopped = true
            close()
        }

        private fun configure(engine: RifeModel): Boolean {
            val bound = when (tier) { 2 -> 512; 1 -> 320; else -> 192 }
            val scale = minOf(1.0, bound.toDouble() / maxOf(w, h))
            fun dimension(n: Int) = (n * scale / 32).roundToInt().coerceAtLeast(2) * 32
            val remaining = frameBudgetBytes - w.toLong() * h * 4 * frameCount
            if (!engine.configure(dimension(w), dimension(h), remaining)) {
                stopForMemory()
                return false
            }
            samples = 0
            p95 = 0
            status = "profiling"
            return true
        }

        fun process(handle: Long, source: VideoDecoderOutputBuffer,
            acquire: () -> VideoDecoderOutputBuffer, publish: (VideoDecoderOutputBuffer) -> Unit) {
            if (stopped) return
            val reason = blockedReason(source.width, source.height)
            if (reason == "low memory") {
                stopForMemory()
                return
            }
            if (reason != null) {
                status = reason
                reset()
                return
            }
            var middle: VideoDecoderOutputBuffer? = null
            try {
                val pixels = checkNotNull(source.data)
                if (source.width != w || source.height != h) {
                    w = source.width
                    h = source.height
                    reset()
                    previous = ByteBuffer.allocateDirect(w * h * 4)
                    model?.let { if (!configure(it)) return }
                }
                val last = checkNotNull(previous)
                val duration = source.timeUs - pts
                if (pts != Long.MIN_VALUE && duration in 33000L..85000L) {
                    val engine = model ?: RifeModel.open(modelFile).also {
                        model = it
                        if (!configure(it)) return
                    }
                    val frame = acquire()
                    middle = frame
                    frame.clear()
                    frame.init(pts + duration / 2, androidx.media3.common.C.VIDEO_OUTPUT_MODE_SURFACE_YUV, null)
                    frame.initForPrivateFrame(w, h)
                    frame.skippedOutputBufferCount = 0
                    frame.format = source.format
                    frame.decoderPrivate = 1L
                    val size = w * h * 4
                    val dest = frame.data?.takeIf { it.capacity() >= size } ?: ByteBuffer.allocateDirect(size)
                    frame.data = dest
                    val begin = System.nanoTime()
                    engine.midpoint(handle, last, pixels, dest, w, h)
                    val elapsedUs = (System.nanoTime() - begin) / 1000
                    val budgetUs = duration * 3 / 4
                    latencies[samples++] = elapsedUs
                    if (samples == latencies.size || elapsedUs > budgetUs * 3) {
                        p95 = latencies.copyOf(samples).sortedArray()[(samples * 95 - 1) / 100]
                        if (samples == latencies.size || p95 > budgetUs) {
                            PlaybackCapabilities.sample(appContext, modelVersion, engine.width, engine.height, p95, budgetUs)
                        }
                        samples = 0
                        if (p95 > budgetUs) {
                            if (engine.dynamic && tier > 0) {
                                tier--
                                if (!configure(engine)) return
                            } else {
                                status = "budget / p95=${p95 / 1000}ms"
                                stopped = true
                                close()
                                return
                            }
                        }
                    }
                    if (elapsedUs <= budgetUs && normalSpeed && !pip && !live) {
                        val speed = if (p95 == 0L) "profiling" else "p95=${p95 / 1000}ms"
                        status = "${engine.width}x${engine.height} / $speed"
                        middle = null
                        publish(frame)
                    }
                } else if (pts != Long.MIN_VALUE) {
                    status = "frame interval"
                }
                last.clear()
                last.put(pixels.duplicate().apply { position(0); limit(w * h * 4) })
                last.flip()
                pts = source.timeUs
            } catch (_: OutOfMemoryError) {
                stopForMemory()
            } catch (error: Exception) {
                android.util.Log.w("CoveVideo", "RIFE stopped: ${error.javaClass.simpleName}")
                status = "inference failed"
                stopped = true
                close()
            } catch (error: LinkageError) {
                android.util.Log.w("CoveVideo", "RIFE runtime unavailable: ${error.javaClass.simpleName}")
                status = "runtime unavailable"
                stopped = true
                close()
            } finally {
                middle?.release()
            }
        }

        override fun close() {
            previous = null
            model?.close()
            model = null
        }
    }
}
