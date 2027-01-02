package com.coveplayer.app

import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class Media3LibassFontconfigTest {
    @Test fun directoriesAliasesAndExclusions() {
        val fonts = File("fonts & <local>")
        val cache = File("cache'&")
        val custom = File("用户&字体")
        val xml = Media3LibassFontconfig.xml(fonts, cache, custom)
        val doc = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(xml.byteInputStream())
        fun values(tag: String) = doc.getElementsByTagName(tag).let { nodes ->
            (0 until nodes.length).map { nodes.item(it).textContent }
        }
        assertEquals(listOf(custom.absolutePath, fonts.absolutePath, "/system/fonts", "/product/fonts"), values("dir"))
        assertEquals(cache.absolutePath, values("cachedir").single())
        for (name in listOf("Clock", "RobotoFlex", "Variable", "-Thin", "-Hairline", "-ExtraLight", "VF")) {
            assertTrue(values("rejectfont").single().contains("*$name*"))
        }
        assertEquals(9, values("alias").size)
        assertTrue(values("alias").all { it.contains("HarmonyOS Sans SC") })
        assertTrue(values("alias").any { it.contains("微软雅黑") })
    }
}
