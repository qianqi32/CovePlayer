package com.coveplayer.app

import android.content.Context
import android.system.Os
import android.util.Log
import java.io.File

internal object Media3LibassFontconfig {
    private val bundled = listOf("Regular", "Medium", "Bold").map {
        "assets/fonts/HarmonyOS_Sans_SC_$it.ttf"
    }

    private fun escape(value: String) = value.replace("&", "&amp;")
        .replace("<", "&lt;").replace(">", "&gt;")
        .replace("\"", "&quot;").replace("'", "&apos;")

    internal fun xml(fonts: File, cache: File, custom: File?) = buildString {
        appendLine("""<?xml version="1.0" encoding="UTF-8"?>""")
        appendLine("<fontconfig>")
        val system = listOf("/system/fonts", "/product/fonts")
        for (dir in listOfNotNull(custom?.absolutePath, fonts.absolutePath) + system) {
            appendLine("<dir>${escape(dir)}</dir>")
        }
        appendLine("<cachedir>${escape(cache.absolutePath)}</cachedir>")
        appendLine("<selectfont><rejectfont>")
        for (dir in system) {
            for (pattern in listOf("Clock", "RobotoFlex", "Variable", "-Thin", "-Hairline", "-ExtraLight", "VF")) {
                appendLine("<glob>$dir/*$pattern*</glob>")
            }
        }
        appendLine("</rejectfont></selectfont>")
        for (family in listOf("sans-serif", "Arial", "Helvetica", "Tahoma", "Verdana",
            "Calibri", "Segoe UI", "Microsoft YaHei", "微软雅黑")) {
            appendLine("""<alias binding="strong"><family>$family</family><prefer>""")
            appendLine("<family>HarmonyOS Sans SC</family><family>Roboto</family>")
            appendLine("<family>Noto Sans CJK SC</family></prefer></alias>")
        }
        appendLine("</fontconfig>")
    }

    @Synchronized
    fun ensureConfigured(context: Context, fallbackFontAsset: String, customFontPath: String?) {
        try {
            val fonts = File(context.cacheDir, "libass_fonts").apply { mkdirs() }
            val root = File(context.cacheDir, "fontconfig")
            val cache = File(root, "cache").apply { mkdirs() }
            val modified = File(context.applicationInfo.sourceDir).lastModified()
            for (asset in (bundled + fallbackFontAsset).distinct()) {
                val target = File(fonts, File(asset).name)
                context.assets.open("flutter_assets/$asset").use { input ->
                    if (target.length() != input.available().toLong() || target.lastModified() < modified || !target.isFile) {
                        val tmp = File(root, "font.tmp")
                        tmp.outputStream().use { input.copyTo(it) }
                        Os.rename(tmp.path, target.path)
                    }
                }
            }
            val custom = customFontPath?.let { File(it) }?.takeIf { it.isFile && it.canRead() }
            val conf = File(root, "fonts.conf")
            val content = xml(fonts, cache, custom?.parentFile)
            if (!conf.isFile || conf.readText() != content) {
                val tmp = File(root, "fonts.tmp")
                tmp.writeText(content)
                Os.rename(tmp.path, conf.path)
            }
            Os.setenv("FONTCONFIG_FILE", conf.absolutePath, true)
            Os.setenv("XDG_CACHE_HOME", root.absolutePath, true)
        } catch (error: Exception) {
            Log.w("Media3Libass", "无法初始化字幕字体配置，继续使用内嵌字体", error)
        }
    }
}
