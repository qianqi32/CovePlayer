package com.coveplayer.app

import android.media.AudioDeviceInfo
import org.junit.Assert.assertEquals
import org.junit.Test

class Media3AudioSyncTest {
    @Test fun stableRouteKeys() {
        assertEquals("bluetooth:Headset", routeKey(AudioDeviceInfo.TYPE_BLUETOOTH_A2DP, " Headset "))
        assertEquals("hdmi", routeKey(AudioDeviceInfo.TYPE_HDMI, "Display"))
        assertEquals("wired", routeKey(AudioDeviceInfo.TYPE_WIRED_HEADPHONES, "Headphones"))
        assertEquals("speaker", routeKey(AudioDeviceInfo.TYPE_BUILTIN_SPEAKER, "Device"))
    }
}
