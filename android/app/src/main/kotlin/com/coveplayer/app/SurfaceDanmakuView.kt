package com.coveplayer.app

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.PorterDuff
import android.graphics.Shader
import android.os.SystemClock
import android.view.Choreographer
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin

internal class SurfaceDanmakuViewFactory(
    private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
        SurfaceDanmakuView(context, messenger, viewId)
}

private data class DanmakuGradient(
    val angle: Float,
    val colors: IntArray,
    val positions: FloatArray,
) {
    fun shader(width: Float, height: Float): LinearGradient {
        val radians = Math.toRadians(angle.toDouble())
        val dx = cos(radians).toFloat()
        val dy = sin(radians).toFloat()
        val extent = (width * abs(dx) + height * abs(dy)) / 2f
        return LinearGradient(
            width / 2f - dx * extent, height / 2f - dy * extent,
            width / 2f + dx * extent, height / 2f + dy * extent,
            colors, positions, Shader.TileMode.CLAMP,
        )
    }
}

private data class SurfaceComment(
    val timeMs: Long,
    val text: String,
    val type: String,
    val color: Int,
    val gradient: DanmakuGradient?,
    val strokeGradient: DanmakuGradient?,
)

private data class VisibleComment(
    val comment: SurfaceComment,
    val lane: Int,
    val width: Float,
    val lifetimeMs: Long,
    val ascent: Float,
    val fillShader: Shader?,
    val strokeShader: Shader?,
)

/** A transparent Android surface with its own clock, tracks and text rasterization. */
private class SurfaceDanmakuView(
    context: Context,
    messenger: BinaryMessenger,
    viewId: Int,
) : PlatformView, SurfaceHolder.Callback, Choreographer.FrameCallback {
    private val density = context.resources.displayMetrics.density
    private val surface = SurfaceView(context).apply {
        setZOrderMediaOverlay(true)
        holder.setFormat(PixelFormat.TRANSLUCENT)
        holder.addCallback(this@SurfaceDanmakuView)
        isClickable = false
        isFocusable = false
    }
    private val channel = MethodChannel(messenger, "${CovePlatformChannels.danmakuSurfaceView}/$viewId")
    private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
    private val edgePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
    private var comments: List<SurfaceComment> = emptyList()
    private val visible = mutableListOf<VisibleComment>()
    private var nextComment = 0
    private var surfaceReady = false
    private var disposed = false
    private var frameScheduled = false
    private var playing = false
    private var anchorPositionMs = 0L
    private var lastReportedPositionMs = Long.MIN_VALUE
    private var anchorTimeMs = SystemClock.uptimeMillis()
    private var speed = 1f
    private var durationMs = 8000L
    private var fontSize = 18f
    private var opacity = .96f
    private var bold = false
    private var strokeWidth = 1.5f
    private var shadow = 0f
    private var lineHeight = 1.6f
    private var avoidOverlap = true
    private var showScroll = true
    private var showTop = true
    private var showBottom = true
    private var scrollMaxRows = 0
    private var topMaxRows = 0
    private var bottomMaxRows = 0

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "update") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            try {
                val values = call.arguments as? Map<*, *>
                    ?: throw IllegalArgumentException("Missing danmaku state")
                update(values)
                result.success(null)
            } catch (error: IllegalArgumentException) {
                result.error("invalid_danmaku", error.message, null)
            }
        }
    }

    override fun getView(): View = surface

    override fun dispose() {
        disposed = true
        channel.setMethodCallHandler(null)
        surface.holder.removeCallback(this)
        Choreographer.getInstance().removeFrameCallback(this)
        visible.clear()
        comments = emptyList()
    }

    override fun surfaceCreated(holder: SurfaceHolder) {
        surfaceReady = true
        rebuild(positionMs())
        scheduleFrame()
    }

    override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
        rebuild(positionMs())
        scheduleFrame()
    }

    override fun surfaceDestroyed(holder: SurfaceHolder) {
        surfaceReady = false
        Choreographer.getInstance().removeFrameCallback(this)
        frameScheduled = false
    }

    private fun update(values: Map<*, *>) {
        val now = SystemClock.uptimeMillis()
        val predicted = positionMs(now)
        val wasPlaying = playing
        val newPosition = (values["positionMs"] as? Number)?.toLong()
            ?: throw IllegalArgumentException("Missing danmaku clock")
        val movedBackward = newPosition < lastReportedPositionMs
        lastReportedPositionMs = newPosition
        val newSpeed = ((values["speed"] as? Number)?.toFloat() ?: 1f).coerceIn(.1f, 8f)
        val changedComments = values.containsKey("comments")
        val previousDuration = durationMs
        val previousFontSize = fontSize
        val previousBold = bold
        val previousStrokeWidth = strokeWidth
        val previousLineHeight = lineHeight
        val previousShowScroll = showScroll
        val previousShowTop = showTop
        val previousShowBottom = showBottom
        val previousScrollRows = scrollMaxRows
        val previousTopRows = topMaxRows
        val previousBottomRows = bottomMaxRows
        if (changedComments) {
            comments = parseComments(values["comments"])
        }
        playing = values["playing"] as? Boolean ?: false
        speed = newSpeed
        durationMs = (((values["duration"] as? Number)?.toFloat() ?: 8f)
            .coerceIn(4f, 20f) * 1000f / speed).toLong()
        fontSize = ((values["fontSize"] as? Number)?.toFloat() ?: 18f).coerceIn(10f, 48f)
        opacity = ((values["opacity"] as? Number)?.toFloat() ?: .96f).coerceIn(0f, 1f)
        bold = values["bold"] as? Boolean ?: false
        strokeWidth = ((values["strokeWidth"] as? Number)?.toFloat() ?: 1.5f).coerceAtLeast(0f)
        shadow = ((values["shadow"] as? Number)?.toFloat() ?: 0f).coerceAtLeast(0f)
        lineHeight = ((values["lineHeight"] as? Number)?.toFloat() ?: 1.6f).coerceIn(1f, 3f)
        avoidOverlap = values["avoidOverlap"] as? Boolean ?: true
        showScroll = values["showScroll"] as? Boolean ?: true
        showTop = values["showTop"] as? Boolean ?: true
        showBottom = values["showBottom"] as? Boolean ?: true
        scrollMaxRows = (values["scrollMaxRows"] as? Number)?.toInt() ?: 0
        topMaxRows = (values["topMaxRows"] as? Number)?.toInt() ?: 0
        bottomMaxRows = (values["bottomMaxRows"] as? Number)?.toInt() ?: 0
        anchorPositionMs = newPosition
        anchorTimeMs = now
        if (changedComments || previousDuration != durationMs ||
            previousFontSize != fontSize || previousLineHeight != lineHeight ||
            previousBold != bold || previousStrokeWidth != strokeWidth ||
            previousShowScroll != showScroll || previousShowTop != showTop ||
            previousShowBottom != showBottom || previousScrollRows != scrollMaxRows ||
            previousTopRows != topMaxRows || previousBottomRows != bottomMaxRows ||
            movedBackward || abs(predicted - newPosition) > 1500L ||
            (wasPlaying && !playing && newPosition < predicted - 500L)) {
            rebuild(newPosition)
        }
        scheduleFrame()
    }

    private fun parseGradient(raw: Any?): DanmakuGradient? {
        val data = raw as? Map<*, *> ?: return null
        val stops = data["stops"] as? List<*> ?: return null
        if (stops.size < 2) return null
        val colors = IntArray(stops.size)
        val positions = FloatArray(stops.size)
        for (index in stops.indices) {
            val stop = stops[index] as? Map<*, *> ?: return null
            colors[index] = (stop["color"] as? Number)?.toInt() ?: return null
            positions[index] = (stop["position"] as? Number)?.toFloat() ?: return null
        }
        return DanmakuGradient((data["angle"] as? Number)?.toFloat() ?: 0f, colors, positions)
    }

    private fun parseComments(raw: Any?): List<SurfaceComment> {
        val entries = raw as? List<*> ?: throw IllegalArgumentException("Missing danmaku comments")
        return entries.mapNotNull { entry ->
            val value = entry as? Map<*, *> ?: return@mapNotNull null
            val text = (value["text"] as? String)?.trim().orEmpty()
            val time = (value["timeMs"] as? Number)?.toLong() ?: return@mapNotNull null
            if (text.isEmpty()) return@mapNotNull null
            val count = (value["count"] as? Number)?.toInt() ?: 1
            SurfaceComment(
                time,
                if (count > 1) "$text ×$count" else text,
                value["type"] as? String ?: "scroll",
                (value["color"] as? Number)?.toInt() ?: Color.WHITE,
                parseGradient(value["gradient"]),
                parseGradient(value["strokeGradient"]),
            )
        }.sortedBy { it.timeMs }
    }

    private fun positionMs(now: Long = SystemClock.uptimeMillis()): Long =
        anchorPositionMs + if (playing) ((now - anchorTimeMs) * speed).toLong() else 0L

    private fun rebuild(position: Long) {
        visible.clear()
        val replayStart = (position - durationMs).coerceAtLeast(0L)
        var low = 0
        var high = comments.size
        while (low < high) {
            val middle = (low + high) / 2
            if (comments[middle].timeMs < replayStart) low = middle + 1
            else high = middle
        }
        nextComment = low
        consume(position)
    }

    private fun consume(position: Long) {
        visible.removeAll { position - it.comment.timeMs >= it.lifetimeMs }
        while (nextComment < comments.size && comments[nextComment].timeMs <= position + 120L) {
            val comment = comments[nextComment++]
            if (comment.type == "special" ||
                (comment.type == "scroll" && !showScroll) ||
                (comment.type == "top" && !showTop) ||
                (comment.type == "bottom" && !showBottom)) continue
            val lifetime = if (comment.type == "scroll") durationMs else (durationMs * .625f).toLong()
            if (position - comment.timeMs >= lifetime) continue
            val width = textWidth(comment.text)
            val lane = findLane(comment, lifetime, position, width)
            if (lane < 0) continue
            val ascent = textPaint.ascent()
            val height = textPaint.descent() - ascent
            visible += VisibleComment(
                comment, lane, width, lifetime, ascent,
                comment.gradient?.shader(width, height),
                comment.strokeGradient?.shader(width, height),
            )
        }
    }

    private fun findLane(comment: SurfaceComment, lifetime: Long, position: Long, width: Float): Int {
        val rows = (surface.height / ((fontSize * lineHeight + strokeWidth) * density))
            .toInt().coerceAtLeast(0)
        val limit = when (comment.type) {
            "top" -> topMaxRows
            "bottom" -> bottomMaxRows
            else -> scrollMaxRows
        }
        val count = if (limit > 0) min(rows, limit) else rows
        for (lane in 0 until count) {
            if (!avoidOverlap) return lane
            val occupied = visible.any { item ->
                if (item.comment.type != comment.type || item.lane != lane) false
                else if (comment.type != "scroll") true
                else {
                    val oldProgress = ((position - item.comment.timeMs).toFloat() /
                        item.lifetimeMs).coerceIn(0f, 1f)
                    val oldRight = surface.width - oldProgress * (surface.width + item.width) + item.width
                    val newSpeed = (surface.width + width) / lifetime
                    val oldSpeed = (surface.width + item.width) / item.lifetimeMs
                    oldRight > surface.width - 24f * density ||
                        (newSpeed > oldSpeed && oldRight / oldSpeed >
                            (surface.width - oldRight) / (newSpeed - oldSpeed))
                }
            }
            if (!occupied) return lane
        }
        return -1
    }

    private fun textWidth(text: String): Float {
        textPaint.textSize = fontSize * density
        textPaint.isFakeBoldText = bold
        return textPaint.measureText(text)
    }

    private fun scheduleFrame() {
        if (!surfaceReady || disposed || frameScheduled) return
        frameScheduled = true
        Choreographer.getInstance().postFrameCallback(this)
    }

    override fun doFrame(frameTimeNanos: Long) {
        frameScheduled = false
        if (!surfaceReady || disposed) return
        val position = positionMs()
        consume(position)
        val canvas = try { surface.holder.lockCanvas() } catch (_: IllegalArgumentException) { null }
        if (canvas != null) {
            try {
                canvas.drawColor(Color.TRANSPARENT, PorterDuff.Mode.CLEAR)
                visible.forEach { drawComment(canvas, it, position) }
            } finally {
                surface.holder.unlockCanvasAndPost(canvas)
            }
        }
        if (playing) scheduleFrame()
    }

    private fun drawComment(canvas: Canvas, item: VisibleComment, position: Long) {
        val rowHeight = (fontSize * lineHeight + strokeWidth) * density
        val baseline = if (item.comment.type == "bottom")
            canvas.height - rowHeight * item.lane - (rowHeight - fontSize * density) / 2f
        else rowHeight * (item.lane + 1) - (rowHeight - fontSize * density) / 2f
        val x = if (item.comment.type == "scroll") {
            val progress = ((position - item.comment.timeMs).toFloat() /
                item.lifetimeMs).coerceIn(0f, 1f)
            canvas.width - progress * (canvas.width + item.width)
        } else (canvas.width - item.width) / 2f
        textPaint.apply {
            textSize = fontSize * density
            isFakeBoldText = bold
            color = item.comment.color
            alpha = (opacity * Color.alpha(item.comment.color)).toInt().coerceIn(0, 255)
            shader = item.fillShader
            if (shadow > 0f) setShadowLayer(shadow * density, 1f, 1f, Color.BLACK)
            else clearShadowLayer()
        }
        // 着色器使用文字框局部坐标，滚动时只移动画布。
        canvas.save()
        canvas.translate(x, baseline + item.ascent)
        if (strokeWidth > 0f) {
            edgePaint.apply {
                textSize = textPaint.textSize
                isFakeBoldText = bold
                color = Color.BLACK
                shader = item.strokeShader
                val lightEdge = item.fillShader != null && item.strokeShader == null
                alpha = ((if (lightEdge) 128 else 255) * opacity).toInt()
                strokeWidth = this@SurfaceDanmakuView.strokeWidth * density
                strokeJoin = Paint.Join.ROUND
            }
            canvas.drawText(item.comment.text, 0f, -item.ascent, edgePaint)
        }
        canvas.drawText(item.comment.text, 0f, -item.ascent, textPaint)
        canvas.restore()
    }
}
