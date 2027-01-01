package com.coveplayer.app

import android.app.ActivityManager
import android.content.Context
import android.content.pm.PackageManager
import android.media.MediaCodecInfo.CodecProfileLevel
import android.media.MediaCodecList
import android.os.Build

internal object PlaybackCapabilities {
    private fun history(context: Context) =
        context.getSharedPreferences("cove_local_rife", Context.MODE_PRIVATE)

    fun sample(context: Context, model: Long, width: Int, height: Int, p95: Long, budget: Long) {
        val prefs = history(context)
        val key = "$model:${Build.FINGERPRINT}:${BuildConfig.MPV_REVISION}"
        val result = "${width}×$height"
        val now = android.os.SystemClock.elapsedRealtime()
        if (prefs.getString("key", "") == key && prefs.getString("size", "") == result &&
            prefs.getBoolean("ok", false) == (p95 <= budget) &&
            now - prefs.getLong("saved", 0L) in 0L..30000L) return
        prefs.edit().putString("key", key).putString("size", result).putLong("saved", now)
            .putBoolean("ok", p95 <= budget).putLong("p95", p95).apply()
    }

    fun inspect(context: Context): Map<String, Any> {
        val formats = mutableSetOf<String>()
        for (codec in MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos) {
            if (codec.isEncoder || (Build.VERSION.SDK_INT >= 29 && !codec.isHardwareAccelerated)) continue
            if (Build.VERSION.SDK_INT < 29 && !codec.name.startsWith("OMX.", true)) continue
            if (codec.name.startsWith("OMX.google.", true) || codec.name.contains(".sw.", true)) continue
            for (type in codec.supportedTypes.filter { it in listOf("video/avc", "video/hevc", "video/av01") }) {
                val caps = try { codec.getCapabilitiesForType(type) } catch (_: IllegalArgumentException) { continue }
                when (type) {
                    "video/avc" -> if (caps.videoCapabilities?.isSizeSupported(3840, 2160) == true) formats += "avc4k"
                    "video/hevc" -> if (caps.profileLevels.any { it.profile in listOf(
                        CodecProfileLevel.HEVCProfileMain10, CodecProfileLevel.HEVCProfileMain10HDR10,
                        CodecProfileLevel.HEVCProfileMain10HDR10Plus) }) formats += "main10"
                    "video/av01" -> formats += "av1"
                }
            }
        }
        val prefs = history(context)
        val file = RifeModel.file(context)
        val measured = file.isFile && prefs.getString("key", "") ==
            "${file.lastModified()}:${Build.FINGERPRINT}:${BuildConfig.MPV_REVISION}"
        return mapOf("formats" to formats.toList(),
            "gl" to context.getSystemService(ActivityManager::class.java).deviceConfigurationInfo.glEsVersion,
            "vk" to context.packageManager.hasSystemFeature(PackageManager.FEATURE_VULKAN_HARDWARE_VERSION),
            "model" to file.isFile, "size" to if (measured) prefs.getString("size", "").orEmpty() else "",
            "p95" to if (measured) prefs.getLong("p95", 0L) else 0L,
            "ok" to (measured && prefs.getBoolean("ok", false)))
    }
}
