// Adapted from PrismPlayer v0.15.128, GPL-3.0-or-later.
package com.coveplayer.app

import android.graphics.SurfaceTexture
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLExt
import android.opengl.EGLSurface
import android.opengl.GLES11Ext
import android.opengl.GLES30
import android.os.Handler
import android.os.HandlerThread
import android.util.Log
import android.view.Surface
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.util.ArrayDeque
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference

/**
 * Zero-copy OpenGL ES 3.0 Dolby Vision Profile 5 renderer for Media3 (ExoPlayer).
 *
 * Pipeline (matching libplacebo's pl_shader_dovi_reshape + PL_COLOR_SYSTEM_DOLBYVISION):
 * 1. MediaCodec HEVC Main 10 hardware decoder outputs raw IPT-PQ-c2 YUV frames to SurfaceTexture.
 * 2. Display shader samples raw unconverted YUV codes via GL_EXT_YUV_target (__samplerExternal2DY2YEXT).
 * 3. Upload RPU parameters on scene changes and evaluate at full precision per pixel:
 *    - Scale normalized [0..1] by (2^depth - 1) / 2^depth and clamp to per-channel pivot range
 *    - Per-segment polynomial or multi-segment MMR reshaping across all 3 channels
 *    - IPT-PQ-c2 -> LMS-PQ -> PQ EOTF -> (HPE LMS->BT.2020 * rgb_to_lms) -> BT.2390 EETF -> BT.709 -> gamma 2.4
 */
internal class DvP5RpuSurface(
    initialOutput: Surface,
    private val onFailure: () -> Unit
) : AutoCloseable {

    private data class PendingFrame(
        val renderTimeNs: Long,
        val rpu: DolbyVisionRpuParser.ParsedRpu
    )

    private val thread = HandlerThread("CoveDvP5GL").apply { start() }
    private val handler = Handler(thread.looper)
    private val closed = AtomicBoolean(false)
    private val failed = AtomicBoolean(false)
    private val pendingFrames = ArrayDeque<PendingFrame>(16)
    private val pendingLock = Any()

    @Volatile
    private var latestRpu: DolbyVisionRpuParser.ParsedRpu = DolbyVisionRpuParser.ParsedRpu.DEFAULT
    private var lastUploadedFingerprint: Long = Long.MIN_VALUE

    private var eglDisplay: EGLDisplay = EGL14.EGL_NO_DISPLAY
    private var eglContext: EGLContext = EGL14.EGL_NO_CONTEXT
    private var eglConfig: EGLConfig? = null
    private var pbufferSurface: EGLSurface = EGL14.EGL_NO_SURFACE
    private var windowSurface: EGLSurface = EGL14.EGL_NO_SURFACE
    private var currentTarget: Surface? = null

    private var oesTexId = 0
    private var displayProgram = 0

    // Display shader uniform locations
    private var uDispStMatrix = -1
    private var uDispFrame = -1

    // RPU uniform locations
    private var uRpuCodeScale = -1
    private var uRpuPivotLo = -1
    private var uRpuPivotHi = -1
    private var uRpuPivots = -1
    private var uRpuSegCoeffs = -1
    private var uRpuMmrData = -1
    private var uRpuIptToLms = -1
    private var uRpuIptOffset = -1
    private var uRpuLmsToBt2020 = -1
    private var uRpuSceneMaxNits = -1
    private var uRpuTargetNits = -1
    private var uRpuToneMapMode = -1

    @Volatile
    private var toneMapModeInt: Int = 0

    private var surfaceTexture: SurfaceTexture? = null
    private var inputSurface: Surface? = null

    private val stMatrix = FloatArray(16)
    private val sizeBuf = IntArray(2)
    private val quadBuffer: FloatBuffer = ByteBuffer.allocateDirect(16 * 4)
        .order(ByteOrder.nativeOrder())
        .asFloatBuffer()
        .apply {
            put(floatArrayOf(
                -1f, -1f, 0f, 0f,
                 1f, -1f, 1f, 0f,
                -1f,  1f, 0f, 1f,
                 1f,  1f, 1f, 1f
            ))
            position(0)
        }

    init {
        val errRef = AtomicReference<Throwable?>(null)
        val latch = CountDownLatch(1)
        handler.post {
            try {
                initGl(initialOutput)
            } catch (t: Throwable) {
                errRef.set(t)
                releaseGl()
            } finally {
                latch.countDown()
            }
        }
        if (!latch.await(3, TimeUnit.SECONDS)) {
            close()
            throw IllegalStateException("DvP5RpuSurface GL init timeout")
        }
        errRef.get()?.let {
            close()
            throw it
        }
    }

    fun inputSurface(): Surface = inputSurface ?: throw IllegalStateException("Input surface unavailable")

    fun onFrameReleased(renderTimeNs: Long, rpu: DolbyVisionRpuParser.ParsedRpu) {
        if (closed.get()) return
        synchronized(pendingLock) {
            if (pendingFrames.size >= 16) pendingFrames.pollFirst()
            pendingFrames.addLast(PendingFrame(renderTimeNs, rpu))
        }
    }

    fun clearPendingFrames() {
        synchronized(pendingLock) {
            pendingFrames.clear()
            latestRpu = DolbyVisionRpuParser.ParsedRpu.DEFAULT
        }
    }

    fun redirect(newTarget: Surface?) {
        if (closed.get()) return
        val latch = CountDownLatch(1)
        handler.post {
            try {
                bindWindowSurface(newTarget)
                if (windowSurface != EGL14.EGL_NO_SURFACE && haveImage) {
                    drawNextFrame(redraw = true)
                }
            } catch (t: Throwable) {
                if (failed.compareAndSet(false, true)) onFailure()
            } finally {
                latch.countDown()
            }
        }
        latch.await(1500, TimeUnit.MILLISECONDS)
    }

    override fun close() {
        if (!closed.compareAndSet(false, true)) return
        val latch = CountDownLatch(1)
        handler.post {
            releaseGl()
            latch.countDown()
        }
        latch.await(1500, TimeUnit.MILLISECONDS)
        thread.quitSafely()
    }

    private fun initGl(target: Surface) {
        eglDisplay = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
        if (eglDisplay == EGL14.EGL_NO_DISPLAY) throw IllegalStateException("No EGL display")
        val ver = IntArray(2)
        if (!EGL14.eglInitialize(eglDisplay, ver, 0, ver, 1)) throw IllegalStateException("eglInitialize failed")

        val cfgAttribs = intArrayOf(
            EGL14.EGL_RED_SIZE, 8,
            EGL14.EGL_GREEN_SIZE, 8,
            EGL14.EGL_BLUE_SIZE, 8,
            EGL14.EGL_ALPHA_SIZE, 8,
            EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT or EGLExt.EGL_OPENGL_ES3_BIT_KHR,
            EGL14.EGL_SURFACE_TYPE, EGL14.EGL_WINDOW_BIT or EGL14.EGL_PBUFFER_BIT,
            EGL14.EGL_NONE
        )
        val configs = arrayOfNulls<EGLConfig>(1)
        val numCfg = IntArray(1)
        if (!EGL14.eglChooseConfig(eglDisplay, cfgAttribs, 0, configs, 0, 1, numCfg, 0) || numCfg[0] <= 0) {
            throw IllegalStateException("No ES3 EGL config")
        }
        eglConfig = configs[0]

        val ctxAttribs = intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 3, EGL14.EGL_NONE)
        eglContext = EGL14.eglCreateContext(eglDisplay, eglConfig, EGL14.EGL_NO_CONTEXT, ctxAttribs, 0)
        if (eglContext == EGL14.EGL_NO_CONTEXT) throw IllegalStateException("eglCreateContext ES3 failed")

        val pbAttribs = intArrayOf(EGL14.EGL_WIDTH, 1, EGL14.EGL_HEIGHT, 1, EGL14.EGL_NONE)
        pbufferSurface = EGL14.eglCreatePbufferSurface(eglDisplay, eglConfig, pbAttribs, 0)
        if (pbufferSurface == EGL14.EGL_NO_SURFACE) throw IllegalStateException("eglCreatePbufferSurface failed")
        if (!EGL14.eglMakeCurrent(eglDisplay, pbufferSurface, pbufferSurface, eglContext)) {
            throw IllegalStateException("eglMakeCurrent pbuffer failed")
        }

        val exts = GLES30.glGetString(GLES30.GL_EXTENSIONS).orEmpty()
        if (!exts.contains("GL_EXT_YUV_target")) {
            throw UnsupportedOperationException("GPU lacks GL_EXT_YUV_target")
        }

        val texIds = IntArray(1)
        GLES30.glGenTextures(1, texIds, 0)
        oesTexId = texIds[0]

        GLES30.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, oesTexId)
        GLES30.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES30.GL_TEXTURE_MIN_FILTER, GLES30.GL_LINEAR)
        GLES30.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES30.GL_TEXTURE_MAG_FILTER, GLES30.GL_LINEAR)
        GLES30.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES30.GL_TEXTURE_WRAP_S, GLES30.GL_CLAMP_TO_EDGE)
        GLES30.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES30.GL_TEXTURE_WRAP_T, GLES30.GL_CLAMP_TO_EDGE)

        displayProgram = linkProgram(DISPLAY_VS, DISPLAY_FS)
        uDispStMatrix = GLES30.glGetUniformLocation(displayProgram, "uStMatrix")
        uDispFrame = GLES30.glGetUniformLocation(displayProgram, "uFrame")
        uRpuCodeScale = GLES30.glGetUniformLocation(displayProgram, "uCodeScale")
        uRpuPivotLo = GLES30.glGetUniformLocation(displayProgram, "uPivotLo")
        uRpuPivotHi = GLES30.glGetUniformLocation(displayProgram, "uPivotHi")
        uRpuPivots = GLES30.glGetUniformLocation(displayProgram, "uPivots")
        uRpuSegCoeffs = GLES30.glGetUniformLocation(displayProgram, "uSegCoeffs")
        uRpuMmrData = GLES30.glGetUniformLocation(displayProgram, "uMmrData")
        uRpuIptToLms = GLES30.glGetUniformLocation(displayProgram, "uIptToLms")
        uRpuIptOffset = GLES30.glGetUniformLocation(displayProgram, "uIptOffset")
        uRpuLmsToBt2020 = GLES30.glGetUniformLocation(displayProgram, "uLmsToBt2020")
        uRpuSceneMaxNits = GLES30.glGetUniformLocation(displayProgram, "uSceneMaxNits")
        uRpuTargetNits = GLES30.glGetUniformLocation(displayProgram, "uTargetNits")
        uRpuToneMapMode = GLES30.glGetUniformLocation(displayProgram, "uToneMapMode")

        GLES30.glUseProgram(displayProgram)
        GLES30.glUniform1i(uRpuToneMapMode, toneMapModeInt)
        uploadMapping(DolbyVisionRpuParser.ParsedRpu.DEFAULT)

        bindWindowSurface(target)

        val st = SurfaceTexture(oesTexId)
        st.setOnFrameAvailableListener({ drawNextFrame() }, handler)
        surfaceTexture = st
        inputSurface = Surface(st)
        Log.i(TAG, "DvP5RpuSurface initialized (GLES3 + GL_EXT_YUV_target + highp RPU)")
    }

    private fun bindWindowSurface(target: Surface?) {
        if (target === currentTarget && windowSurface != EGL14.EGL_NO_SURFACE) return
        if (windowSurface != EGL14.EGL_NO_SURFACE) {
            EGL14.eglMakeCurrent(eglDisplay, pbufferSurface, pbufferSurface, eglContext)
            EGL14.eglDestroySurface(eglDisplay, windowSurface)
            windowSurface = EGL14.EGL_NO_SURFACE
        }
        currentTarget = target
        if (target != null && target.isValid) {
            val attribs = intArrayOf(EGL14.EGL_NONE)
            windowSurface = EGL14.eglCreateWindowSurface(eglDisplay, eglConfig, target, attribs, 0)
            if (windowSurface == EGL14.EGL_NO_SURFACE) {
                throw IllegalStateException("eglCreateWindowSurface failed")
            }
            EGL14.eglMakeCurrent(eglDisplay, windowSurface, windowSurface, eglContext)
        } else {
            EGL14.eglMakeCurrent(eglDisplay, pbufferSurface, pbufferSurface, eglContext)
        }
    }

    private var frameAspect = 0f
    private var scaleMode = "FIT"
    private var rotationDeg = 0
    private var mirrorX = false
    private var zoomFactor = 1f
    private var haveImage = false

    fun setDisplay(aspect: Float, mode: String) {
        handler.post {
            if (closed.get()) return@post
            if (aspect > 0f && aspect.isFinite()) frameAspect = aspect
            scaleMode = mode
            if (haveImage) drawNextFrame(redraw = true)
        }
    }

    private fun computeAdaptiveTargetNits(sceneAvgNits: Float, sceneMaxNits: Float): Float {
        val raw = if (sceneAvgNits > 0f) {
            val t = ((sceneAvgNits - 10f) / 90f).coerceIn(0f, 1f)
            115f + 60f * t
        } else {
            if (sceneMaxNits in 1f..400f) 120f else 130f
        }
        return (kotlin.math.round(raw / 5f) * 5f).coerceIn(115f, 175f)
    }

    private fun matchPendingFrame(stamp: Long): PendingFrame? = synchronized(pendingLock) {
        val match = pendingFrames.indexOfFirst { it.renderTimeNs == stamp }
        if (match >= 0) repeat(match) { pendingFrames.pollFirst() }
        val head = pendingFrames.peekFirst()
        if (head != null && (match >= 0 || head.renderTimeNs == 0L || head.renderTimeNs < stamp)) {
            pendingFrames.removeFirst().also { latestRpu = it.rpu }
        } else null
    }

    private fun drawNextFrame(redraw: Boolean = false) {
        if (closed.get() || failed.get()) return
        val st = surfaceTexture ?: return
        try {

            if (windowSurface == EGL14.EGL_NO_SURFACE) {
                EGL14.eglMakeCurrent(eglDisplay, pbufferSurface, pbufferSurface, eglContext)
                st.updateTexImage()
                st.getTransformMatrix(stMatrix)
                // A paused frame may be presented immediately on reattach, without another callback.
                val mapping = matchPendingFrame(st.timestamp)?.rpu ?: latestRpu
                if (mapping.fingerprint != lastUploadedFingerprint) uploadMapping(mapping)
                haveImage = true
                return
            }

            if (!EGL14.eglMakeCurrent(eglDisplay, windowSurface, windowSurface, eglContext)) {
                return
            }
            var renderTimeNs = 0L
            if (!redraw) {
                st.updateTexImage()
                st.getTransformMatrix(stMatrix)

                // updateTexImage can skip queued buffers. Match the acquired image, not the callback.
                val pending = matchPendingFrame(st.timestamp)
                val rpu = pending?.rpu ?: latestRpu
                renderTimeNs = pending?.renderTimeNs ?: 0L
                if (rpu.fingerprint != lastUploadedFingerprint) {
                    uploadMapping(rpu)
                }

                haveImage = true
            }

            EGL14.eglQuerySurface(eglDisplay, windowSurface, EGL14.EGL_WIDTH, sizeBuf, 0)
            EGL14.eglQuerySurface(eglDisplay, windowSurface, EGL14.EGL_HEIGHT, sizeBuf, 1)
            val w = sizeBuf[0]
            val h = sizeBuf[1]
            if (w <= 0 || h <= 0) return

            GLES30.glBindFramebuffer(GLES30.GL_FRAMEBUFFER, 0)
            // The EGL window stays full size. Fit inside its current buffer, including on pause.
            val swapped = rotationDeg % 180 != 0
            val effAspect = if (frameAspect > 0f) (if (swapped) 1f / frameAspect else frameAspect) else 0f
            var vw = w
            var vh = h
            if (effAspect > 0f && scaleMode != "STRETCH") {
                val wide = effAspect > w.toFloat() / h
                if (wide == (scaleMode == "FIT")) {
                    vh = (w / effAspect + 0.5f).toInt().coerceAtLeast(1)
                } else {
                    vw = (h * effAspect + 0.5f).toInt().coerceAtLeast(1)
                }
            }
            vw = (vw * zoomFactor + 0.5f).toInt().coerceAtLeast(1)
            vh = (vh * zoomFactor + 0.5f).toInt().coerceAtLeast(1)
            if (vw < w || vh < h) {
                GLES30.glClearColor(0f, 0f, 0f, 1f)
                GLES30.glClear(GLES30.GL_COLOR_BUFFER_BIT)
            }
            GLES30.glViewport((w - vw) / 2, (h - vh) / 2, vw, vh)
            GLES30.glUseProgram(displayProgram)

            GLES30.glUniformMatrix4fv(uDispStMatrix, 1, false, stMatrix, 0)
            GLES30.glActiveTexture(GLES30.GL_TEXTURE0)
            GLES30.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, oesTexId)
            GLES30.glUniform1i(uDispFrame, 0)

            drawFullscreenQuad()

            if (renderTimeNs > 0L) {
                EGLExt.eglPresentationTimeANDROID(eglDisplay, windowSurface, renderTimeNs)
            }
            check(GLES30.glGetError() == GLES30.GL_NO_ERROR && EGL14.eglSwapBuffers(eglDisplay, windowSurface))
        } catch (t: Throwable) {
            Log.e(TAG, "drawNextFrame failed: ${t.message}")
            if (failed.compareAndSet(false, true)) {
                onFailure()
            }
        }
    }

    private fun uploadMapping(rpu: DolbyVisionRpuParser.ParsedRpu) {
        val pivotLo = FloatArray(3)
        val pivotHi = FloatArray(3)
        // 3 channels x 8 interior pivot slots (packed into 6 vec4s = 24 floats; indices 0..6 per channel)
        val pivotsPacked = FloatArray(24) { 1e9f }
        // 3 channels x 8 segments x vec4 = 96 floats
        // Poly: (c0, c1, c2, 0.0); MMR: (mmrConst, mmrBaseVec4Idx, 0.0, mmrOrder)
        val segCoeffs = FloatArray(24 * 4)
        // Up to 144 vec4s = 576 floats (24 full 3rd-order MMR segments, 2 vec4s per order)
        val mmrData = FloatArray(MAX_MMR_VEC4 * 4)
        var mmrVec4Cursor = 0

        for (c in 0 until 3) {
            val ch = rpu.channels[c]
            val segs = ch.numSegments.coerceIn(1, 8)
            pivotLo[c] = ch.pivots.firstOrNull() ?: 0f
            pivotHi[c] = ch.pivots.lastOrNull() ?: 1f

            // Store interior pivots [1 .. segs-1] at channel slot c*8 .. c*8+6, sentinel 1e9f for rest
            for (i in 0 until 7) {
                pivotsPacked[c * 8 + i] = if (i + 1 < segs) ch.pivots[i + 1] else 1e9f
            }

            for (s in 0 until segs) {
                val seg = ch.segments[s]
                val dst = (c * 8 + s) * 4
                if (!seg.isMmr) {
                    segCoeffs[dst + 0] = seg.polyC0
                    segCoeffs[dst + 1] = seg.polyC1
                    segCoeffs[dst + 2] = seg.polyC2
                    segCoeffs[dst + 3] = 0f
                } else {
                    val ord = seg.mmrOrder.coerceIn(1, 3)
                    val neededVec4s = ord * 2
                    if (mmrVec4Cursor + neededVec4s <= MAX_MMR_VEC4) {
                        val baseIdx = mmrVec4Cursor
                        for (o in 0 until ord) {
                            val src = o * 7
                            val v0 = (mmrVec4Cursor++) * 4
                            mmrData[v0 + 0] = seg.mmrCoefs[src + 0]
                            mmrData[v0 + 1] = seg.mmrCoefs[src + 1]
                            mmrData[v0 + 2] = seg.mmrCoefs[src + 2]
                            mmrData[v0 + 3] = 0f
                            val v1 = (mmrVec4Cursor++) * 4
                            mmrData[v1 + 0] = seg.mmrCoefs[src + 3]
                            mmrData[v1 + 1] = seg.mmrCoefs[src + 4]
                            mmrData[v1 + 2] = seg.mmrCoefs[src + 5]
                            mmrData[v1 + 3] = seg.mmrCoefs[src + 6]
                        }
                        segCoeffs[dst + 0] = seg.mmrConstant
                        segCoeffs[dst + 1] = baseIdx.toFloat()
                        segCoeffs[dst + 2] = 0f
                        segCoeffs[dst + 3] = ord.toFloat()
                    } else {
                        // Overflow safety: identity polynomial
                        segCoeffs[dst + 0] = 0f
                        segCoeffs[dst + 1] = 1f
                        segCoeffs[dst + 2] = 0f
                        segCoeffs[dst + 3] = 0f
                    }
                }
            }
        }

        val depth = rpu.blBitDepth.coerceIn(8, 12)
        val codeScale = ((1 shl depth) - 1).toFloat() / (1 shl depth).toFloat()

        GLES30.glUseProgram(displayProgram)

        GLES30.glUniform1f(uRpuCodeScale, codeScale)
        GLES30.glUniform3fv(uRpuPivotLo, 1, pivotLo, 0)
        GLES30.glUniform3fv(uRpuPivotHi, 1, pivotHi, 0)
        GLES30.glUniform4fv(uRpuPivots, 6, pivotsPacked, 0)
        GLES30.glUniform4fv(uRpuSegCoeffs, 24, segCoeffs, 0)
        GLES30.glUniform4fv(uRpuMmrData, MAX_MMR_VEC4, mmrData, 0)
        GLES30.glUniformMatrix3fv(uRpuIptToLms, 1, false, toColMajor3x3(rpu.iptToLms), 0)
        GLES30.glUniform3fv(uRpuIptOffset, 1, rpu.iptOffset, 0)
        GLES30.glUniformMatrix3fv(uRpuLmsToBt2020, 1, false, toColMajor3x3(rpu.lmsToBt2020), 0)
        val targetNits = computeAdaptiveTargetNits(rpu.sceneAvgNits, rpu.sceneMaxNits)
        GLES30.glUniform1f(uRpuSceneMaxNits, rpu.sceneMaxNits.coerceIn(100f, 10000f))
        GLES30.glUniform1f(uRpuTargetNits, targetNits)
        GLES30.glUniform1i(uRpuToneMapMode, toneMapModeInt)

        lastUploadedFingerprint = rpu.fingerprint
    }

    private fun drawFullscreenQuad() {
        quadBuffer.position(0)
        GLES30.glEnableVertexAttribArray(0)
        GLES30.glVertexAttribPointer(0, 2, GLES30.GL_FLOAT, false, 16, quadBuffer)
        quadBuffer.position(2)
        GLES30.glEnableVertexAttribArray(1)
        GLES30.glVertexAttribPointer(1, 2, GLES30.GL_FLOAT, false, 16, quadBuffer)
        GLES30.glDrawArrays(GLES30.GL_TRIANGLE_STRIP, 0, 4)
    }

    private fun toColMajor3x3(rowMajor: FloatArray): FloatArray = floatArrayOf(
        rowMajor[0], rowMajor[3], rowMajor[6],
        rowMajor[1], rowMajor[4], rowMajor[7],
        rowMajor[2], rowMajor[5], rowMajor[8]
    )

    private fun linkProgram(vsSrc: String, fsSrc: String): Int {
        val vs = compileShader(GLES30.GL_VERTEX_SHADER, vsSrc)
        val fs = compileShader(GLES30.GL_FRAGMENT_SHADER, fsSrc)
        val prog = GLES30.glCreateProgram()
        GLES30.glAttachShader(prog, vs)
        GLES30.glAttachShader(prog, fs)
        GLES30.glLinkProgram(prog)
        val status = IntArray(1)
        GLES30.glGetProgramiv(prog, GLES30.GL_LINK_STATUS, status, 0)
        GLES30.glDeleteShader(vs)
        GLES30.glDeleteShader(fs)
        if (status[0] == 0) {
            val log = GLES30.glGetProgramInfoLog(prog)
            GLES30.glDeleteProgram(prog)
            throw IllegalStateException("Program link failed: $log")
        }
        return prog
    }

    private fun compileShader(type: Int, src: String): Int {
        val shader = GLES30.glCreateShader(type)
        GLES30.glShaderSource(shader, src)
        GLES30.glCompileShader(shader)
        val status = IntArray(1)
        GLES30.glGetShaderiv(shader, GLES30.GL_COMPILE_STATUS, status, 0)
        if (status[0] == 0) {
            val log = GLES30.glGetShaderInfoLog(shader)
            GLES30.glDeleteShader(shader)
            throw IllegalStateException("Shader compile failed ($type): $log")
        }
        return shader
    }

    private fun releaseGl() {
        runCatching { inputSurface?.release() }
        runCatching { surfaceTexture?.release() }
        inputSurface = null
        surfaceTexture = null
        if (eglDisplay != EGL14.EGL_NO_DISPLAY) {
            if (pbufferSurface != EGL14.EGL_NO_SURFACE && eglContext != EGL14.EGL_NO_CONTEXT) {
                EGL14.eglMakeCurrent(eglDisplay, pbufferSurface, pbufferSurface, eglContext)
            }
            if (displayProgram != 0) GLES30.glDeleteProgram(displayProgram)
            if (oesTexId != 0) GLES30.glDeleteTextures(1, intArrayOf(oesTexId), 0)
            EGL14.eglMakeCurrent(eglDisplay, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
            if (windowSurface != EGL14.EGL_NO_SURFACE) EGL14.eglDestroySurface(eglDisplay, windowSurface)
            if (pbufferSurface != EGL14.EGL_NO_SURFACE) EGL14.eglDestroySurface(eglDisplay, pbufferSurface)
            if (eglContext != EGL14.EGL_NO_CONTEXT) EGL14.eglDestroyContext(eglDisplay, eglContext)
            EGL14.eglTerminate(eglDisplay)
        }
        eglDisplay = EGL14.EGL_NO_DISPLAY
        eglContext = EGL14.EGL_NO_CONTEXT
        windowSurface = EGL14.EGL_NO_SURFACE
        pbufferSurface = EGL14.EGL_NO_SURFACE
        currentTarget = null
    }

    companion object {
        private const val TAG = "DvP5RpuSurface"
        private const val MAX_MMR_VEC4 = 144

        @Volatile
        private var cachedSupported: Boolean? = null

        /** Probes once whether this GPU supports GLES 3.0 + GL_EXT_YUV_target. */
        fun isSupported(): Boolean {
            cachedSupported?.let { return it }
            val result = runCatching {
                val dpy = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
                if (dpy == EGL14.EGL_NO_DISPLAY) return@runCatching false
                val ver = IntArray(2)
                if (!EGL14.eglInitialize(dpy, ver, 0, ver, 1)) return@runCatching false
                val cfgAttribs = intArrayOf(
                    EGL14.EGL_RED_SIZE, 8,
                    EGL14.EGL_GREEN_SIZE, 8,
                    EGL14.EGL_BLUE_SIZE, 8,
                    EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT or EGLExt.EGL_OPENGL_ES3_BIT_KHR,
                    EGL14.EGL_SURFACE_TYPE, EGL14.EGL_PBUFFER_BIT,
                    EGL14.EGL_NONE
                )
                val cfgs = arrayOfNulls<EGLConfig>(1)
                val num = IntArray(1)
                if (!EGL14.eglChooseConfig(dpy, cfgAttribs, 0, cfgs, 0, 1, num, 0) || num[0] <= 0) {
                    EGL14.eglTerminate(dpy)
                    return@runCatching false
                }
                val ctx = EGL14.eglCreateContext(
                    dpy, cfgs[0], EGL14.EGL_NO_CONTEXT,
                    intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 3, EGL14.EGL_NONE), 0
                )
                if (ctx == EGL14.EGL_NO_CONTEXT) {
                    EGL14.eglTerminate(dpy)
                    return@runCatching false
                }
                val surf = EGL14.eglCreatePbufferSurface(
                    dpy, cfgs[0],
                    intArrayOf(EGL14.EGL_WIDTH, 1, EGL14.EGL_HEIGHT, 1, EGL14.EGL_NONE), 0
                )
                val ok = if (surf != EGL14.EGL_NO_SURFACE && EGL14.eglMakeCurrent(dpy, surf, surf, ctx)) {
                    val exts = GLES30.glGetString(GLES30.GL_EXTENSIONS).orEmpty()
                    exts.contains("GL_EXT_YUV_target")
                } else false
                EGL14.eglMakeCurrent(dpy, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
                if (surf != EGL14.EGL_NO_SURFACE) EGL14.eglDestroySurface(dpy, surf)
                EGL14.eglDestroyContext(dpy, ctx)
                EGL14.eglTerminate(dpy)
                ok
            }.getOrDefault(false)
            cachedSupported = result
            Log.i(TAG, "GL_EXT_YUV_target probe result: $result")
            return result
        }

        private const val DISPLAY_VS = """#version 300 es
layout(location = 0) in vec2 aPos;
layout(location = 1) in vec2 aUv;
uniform mat4 uStMatrix;
out vec2 vUv;
void main() {
    gl_Position = vec4(aPos, 0.0, 1.0);
    vUv = (uStMatrix * vec4(aUv, 0.0, 1.0)).xy;
}
"""

        private const val DISPLAY_FS = """#version 300 es
#extension GL_OES_EGL_image_external_essl3 : require
#extension GL_EXT_YUV_target : require
precision highp float;
in vec2 vUv;
uniform highp __samplerExternal2DY2YEXT uFrame;
uniform float uCodeScale;
uniform vec3 uPivotLo;
uniform vec3 uPivotHi;
uniform vec4 uPivots[6];
uniform vec4 uSegCoeffs[24];
uniform vec4 uMmrData[144];
uniform mat3 uIptToLms;
uniform vec3 uIptOffset;
uniform mat3 uLmsToBt2020;
uniform float uSceneMaxNits;
uniform float uTargetNits;
uniform int uToneMapMode;
out vec4 fragColor;

float reshapeChannel(int c, vec3 sig) {
    float s = (c == 0) ? sig.x : ((c == 1) ? sig.y : sig.z);
    vec4 p0 = uPivots[c * 2];
    vec4 p1 = uPivots[c * 2 + 1];
    int seg = 0;
    if (s >= p0.x) seg = 1;
    if (s >= p0.y) seg = 2;
    if (s >= p0.z) seg = 3;
    if (s >= p0.w) seg = 4;
    if (s >= p1.x) seg = 5;
    if (s >= p1.y) seg = 6;
    if (s >= p1.z) seg = 7;

    vec4 cf = uSegCoeffs[c * 8 + seg];
    if (cf.w < 0.5) {
        return clamp((cf.z * s + cf.y) * s + cf.x, 0.0, 1.0);
    }

    int mmrIdx = int(cf.y + 0.5);
    int ord = int(cf.w + 0.5);
    vec4 sigX;
    sigX.xyz = sig.xxy * sig.yzz;
    sigX.w = sigX.x * sig.z;
    float acc = cf.x;
    acc += dot(uMmrData[mmrIdx + 0].xyz, sig);
    acc += dot(uMmrData[mmrIdx + 1], sigX);
    if (ord >= 2) {
        vec3 sig2 = sig * sig;
        vec4 sigX2 = sigX * sigX;
        acc += dot(uMmrData[mmrIdx + 2].xyz, sig2);
        acc += dot(uMmrData[mmrIdx + 3], sigX2);
        if (ord >= 3) {
            acc += dot(uMmrData[mmrIdx + 4].xyz, sig2 * sig);
            acc += dot(uMmrData[mmrIdx + 5], sigX2 * sigX);
        }
    }
    return clamp(acc, 0.0, 1.0);
}

float pqToLinearNits(float x) {
    const float m1 = 2610.0 / 16384.0;
    const float m2 = 2523.0 / 32.0;
    const float c1 = 3424.0 / 4096.0;
    const float c2 = 2413.0 / 128.0;
    const float c3 = 2392.0 / 128.0;
    float p = pow(clamp(x, 0.0, 1.0), 1.0 / m2);
    float num = max(p - c1, 0.0);
    float den = max(c2 - c3 * p, 1e-6);
    return pow(num / den, 1.0 / m1) * 10000.0;
}

float linearNitsToPq(float nits) {
    const float m1 = 2610.0 / 16384.0;
    const float m2 = 2523.0 / 32.0;
    const float c1 = 3424.0 / 4096.0;
    const float c2 = 2413.0 / 128.0;
    const float c3 = 2392.0 / 128.0;
    float y = pow(clamp(nits / 10000.0, 0.0, 1.0), m1);
    return pow((c1 + c2 * y) / (1.0 + c3 * y), m2);
}

vec3 linearToDisplay(vec3 c) {
    // ITU-R BT.1886 (gamma 2.4) matches libplacebo's SDR target TRC and lifts dark/mid tones cleanly.
    return pow(max(c, vec3(0.0)), vec3(1.0 / 2.4));
}

void main() {
    vec3 yuv = clamp(texture(uFrame, vUv).rgb, 0.0, 1.0);
    // Align GPU [0..1] (code / (2^depth - 1)) to RPU domain (code / 2^depth) and clamp to pivots
    vec3 sig = clamp(yuv * uCodeScale, uPivotLo, uPivotHi);

    vec3 ipt = vec3(
        reshapeChannel(0, sig),
        reshapeChannel(1, sig),
        reshapeChannel(2, sig)
    );

    // IPT-PQ-c2 -> LMS-PQ -> linear LMS (nits) -> linear BT.2020 (nits)
    vec3 lmsPq = clamp(uIptToLms * (ipt - uIptOffset), 0.0, 1.0);
    vec3 lmsLin = vec3(
        pqToLinearNits(lmsPq.x),
        pqToLinearNits(lmsPq.y),
        pqToLinearNits(lmsPq.z)
    );
    vec3 rgb2020 = max(uLmsToBt2020 * lmsLin, vec3(0.0));

    // Adaptive SDR diffuse reference white (from RPU L1 avg_pq) + selectable BT.2390 / libplacebo BT.2446A
    // Keep the BT.2446A reference stable across scene changes.
    float targetNits = uToneMapMode == 1 ? 203.0 : clamp(uTargetNits, 100.0, 203.0);
    float peak = max(rgb2020.r, max(rgb2020.g, rgb2020.b));
    if (peak > 1e-5 && uSceneMaxNits > targetNits) {
        if (uToneMapMode == 1) {
            float phdr = 1.0 + 32.0 * pow(uSceneMaxNits / 10000.0, 1.0 / 2.4);
            float psdr = 1.0 + 32.0 * pow(targetNits / 10000.0, 1.0 / 2.4);
            float x = pow(clamp(peak / uSceneMaxNits, 0.0, 1.0), 1.0 / 2.4);
            x = log(1.0 + (phdr - 1.0) * x) / log(phdr);
            if (x <= 0.7399) {
                x = 1.0770 * x;
            } else if (x < 0.9909) {
                x = (-1.1510 * x + 2.7811) * x - 0.6302;
            } else {
                x = 0.5 * x + 0.5;
            }
            x = (pow(psdr, x) - 1.0) / (psdr - 1.0);
            float mappedNits = pow(max(x, 0.0), 2.4) * targetNits;
            rgb2020 *= (mappedNits / peak);
        } else {
            float lMax = max(linearNitsToPq(uSceneMaxNits), 1e-5);
            float maxLum = linearNitsToPq(targetNits) / lMax;
            float e1 = clamp(linearNitsToPq(peak) / lMax, 0.0, 1.0);
            float ks = 1.5 * maxLum - 0.5;
            float e2 = e1;
            if (e1 >= ks && ks < 1.0) {
                float t = clamp((e1 - ks) / max(1.0 - ks, 1e-5), 0.0, 1.0);
                float t2 = t * t;
                float t3 = t2 * t;
                e2 = (2.0 * t3 - 3.0 * t2 + 1.0) * ks
                   + (t3 - 2.0 * t2 + t) * (1.0 - ks)
                   + (-2.0 * t3 + 3.0 * t2) * maxLum;
            }
            float mappedNits = pqToLinearNits(e2 * lMax);
            rgb2020 *= (mappedNits / peak);
        }
    }

    vec3 rgb2020Norm = rgb2020 / targetNits;

    // Linear BT.2020 -> Linear BT.709 (column-major constructor)
    const mat3 bt2020To709 = mat3(
         1.6604910, -0.1245505, -0.0181508,
        -0.5876411,  1.1328999, -0.1005789,
        -0.0728499, -0.0083494,  1.1187297
    );
    // Preserve in-gamut values. Reduce chroma toward the same luminance only
    // when a BT.2020 highlight would clip one or more BT.709 channels.
    vec3 rgb709 = bt2020To709 * rgb2020Norm;
    float low = min(rgb709.r, min(rgb709.g, rgb709.b));
    float high = max(rgb709.r, max(rgb709.g, rgb709.b));
    if (low < 0.0 || high > 1.0) {
        float y = clamp(dot(rgb709, vec3(0.2126, 0.7152, 0.0722)), 0.0, 1.0);
        float chroma = min(y / max(y - low, 1e-6), (1.0 - y) / max(high - y, 1e-6));
        rgb709 = clamp(mix(vec3(y), rgb709, clamp(chroma, 0.0, 1.0)), 0.0, 1.0);
    }
    fragColor = vec4(linearToDisplay(rgb709), 1.0);
}
"""
    }
}
