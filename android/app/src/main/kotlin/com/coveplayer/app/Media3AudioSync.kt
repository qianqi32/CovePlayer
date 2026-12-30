package com.coveplayer.app

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper

internal fun routeKey(type: Int, name: String): String = when (type) {
    AudioDeviceInfo.TYPE_BLUETOOTH_A2DP, AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
    AudioDeviceInfo.TYPE_BLE_HEADSET, AudioDeviceInfo.TYPE_BLE_SPEAKER,
    AudioDeviceInfo.TYPE_HEARING_AID, AudioDeviceInfo.TYPE_BLE_BROADCAST -> "bluetooth:${name.trim()}"
    AudioDeviceInfo.TYPE_WIRED_HEADSET, AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
    AudioDeviceInfo.TYPE_USB_HEADSET, AudioDeviceInfo.TYPE_USB_DEVICE -> "wired"
    AudioDeviceInfo.TYPE_HDMI, AudioDeviceInfo.TYPE_HDMI_ARC, AudioDeviceInfo.TYPE_HDMI_EARC -> "hdmi"
    else -> "speaker"
}

internal class Media3AudioSync(context: Context, private val changed: (String) -> Unit) : AudioDeviceCallback() {
    private val audio = context.getSystemService(AudioManager::class.java)
    private val handler = Handler(Looper.getMainLooper())
    private val attributes = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).build()
    private val refresh = Runnable { update() }
    private var previous: String? = null

    fun start() {
        audio.registerAudioDeviceCallback(this, handler)
        update()
    }

    fun close() {
        audio.unregisterAudioDeviceCallback(this)
        handler.removeCallbacks(refresh)
    }

    fun update(): String {
        val selected = if (Build.VERSION.SDK_INT >= 33) audio.getAudioDevicesForAttributes(attributes).firstOrNull() else null
        val device = selected ?: audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS).firstOrNull {
            routeKey(it.type, "") != "speaker"
        }
        val key = device?.let { routeKey(it.type, it.productName.toString()) } ?: "speaker"
        if (previous != key) {
            previous = key
            changed(key)
        }
        return key
    }

    private fun schedule() {
        handler.removeCallbacks(refresh)
        handler.postDelayed(refresh, 250)
    }

    override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>) = schedule()
    override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>) = schedule()
}
