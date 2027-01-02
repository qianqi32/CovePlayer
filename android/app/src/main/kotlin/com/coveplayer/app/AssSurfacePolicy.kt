package com.coveplayer.app

import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import kotlin.math.sqrt

internal data class AssSurfacePolicy(val canvas: Boolean = false, val pixels: Int = 0) {
    companion object {
        fun from(values: Map<*, *>): AssSurfacePolicy {
            val mode = values["exoAssRenderMode"] ?: "openGl"
            val max = values["exoAssMaxRenderPixels"] ?: 0
            require(mode == "canvas" || mode == "openGl")
            require(max is Int && max in setOf(0, 921600, 2073600))
            return AssSurfacePolicy(mode == "canvas", max)
        }
    }

    fun size(w: Int, h: Int): Pair<Int, Int> {
        if (pixels == 0 || w.toLong() * h <= pixels) return w to h
        val ratio = sqrt(pixels.toDouble() / w / h)
        return (w * ratio).toInt().coerceAtLeast(1) to (h * ratio).toInt().coerceAtLeast(1)
    }

    fun attach(parent: ViewGroup, child: View): View {
        val container = object : FrameLayout(parent.context) {
            override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
                super.onMeasure(widthMeasureSpec, heightMeasureSpec)
                val (w, h) = size(measuredWidth, measuredHeight)
                if (w <= 0 || h <= 0) return
                child.measure(MeasureSpec.makeMeasureSpec(w, MeasureSpec.EXACTLY),
                    MeasureSpec.makeMeasureSpec(h, MeasureSpec.EXACTLY))
                child.pivotX = 0f
                child.pivotY = 0f
                child.scaleX = measuredWidth.toFloat() / w
                child.scaleY = measuredHeight.toFloat() / h
            }
        }
        container.addView(child)
        parent.addView(container, FrameLayout.LayoutParams(-1, -1))
        return container
    }
}
