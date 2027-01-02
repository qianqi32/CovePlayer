package com.coveplayer.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.IBinder
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

class McpForegroundService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == "com.coveplayer.app.STOP_MCP") {
            stopRequested?.invoke()
            stopSelf()
            return START_NOT_STICKY
        }
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(NotificationChannel("mcp", "MCP 远程控制", NotificationManager.IMPORTANCE_LOW))
        val stop = PendingIntent.getService(this, 0,
            Intent(this, McpForegroundService::class.java).setAction("com.coveplayer.app.STOP_MCP"),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val notice = Notification.Builder(this, "mcp").setContentTitle("CovePlayer · MCP 远程控制")
            .setContentText(intent?.getStringExtra("url")).setOngoing(true)
            .setSmallIcon(android.R.drawable.stat_sys_upload_done)
            .addAction(Notification.Action.Builder(null, "停止", stop).build()).build()
        startForeground(18932, notice)
        return START_NOT_STICKY
    }

    companion object { internal var stopRequested: (() -> Unit)? = null }
}

internal class McpChannel(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "cove_player/mcp")
    private val discovery = McpDiscovery(context)
    private val intent = Intent(context, McpForegroundService::class.java)
    init {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "mcpNetworkTypes" -> return@setMethodCallHandler result.success(networkTypes())
                    "mcpStartService" -> {
                        McpForegroundService.stopRequested = { channel.invokeMethod("mcpStopService", null) }
                        context.startForegroundService(intent.putExtra("url", call.argument<String>("url")))
                    }
                    "mcpStopService" -> stop()
                    "mcpRegisterMdns" -> discovery.start(call.argument<Int>("port")!!, "android",
                        call.argument<String>("version")!!) {
                        android.os.Handler(context.mainLooper).post { channel.invokeMethod("mcpDiscoveryFailed", null) }
                    }
                    "mcpUnregisterMdns" -> discovery.stop()
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            } catch (_: Exception) { result.error("mcp", "MCP 服务不可用", null) }
        }
    }
    // VPN 可能是默认网络，需要同时查看底层 Wi-Fi 和以太网。
    @Suppress("DEPRECATION")
    private fun networkTypes(): Map<String, String> {
        val manager = context.getSystemService(ConnectivityManager::class.java)
        val types = mutableMapOf<String, String>()
        for (network in manager.allNetworks) {
            val caps = manager.getNetworkCapabilities(network) ?: continue
            val link = manager.getLinkProperties(network) ?: continue
            val type = when {
                caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN) -> "vpn"
                caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
                caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> "ethernet"
                caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "mobile"
                else -> continue
            }
            for (address in link.linkAddresses) {
                address.address.hostAddress?.let { types[it] = type }
            }
        }
        return types
    }

    fun stop() {
        discovery.stop()
        McpForegroundService.stopRequested = null
        context.stopService(intent)
    }
}
