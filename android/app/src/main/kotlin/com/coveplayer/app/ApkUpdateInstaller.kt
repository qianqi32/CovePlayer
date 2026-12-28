package com.coveplayer.app

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

@Suppress("DEPRECATION")
class ApkUpdateInstaller(private val activity: Activity) {
    private val manager get() = activity.packageManager
    private val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES
    private fun allowed() = Build.VERSION.SDK_INT < 26 || manager.canRequestPackageInstalls()
    private fun installed() = manager.getPackageInfo(activity.packageName, flags)
    private fun signatures(info: PackageInfo) = if (Build.VERSION.SDK_INT >= 28)
        info.signingInfo?.apkContentsSigners.orEmpty().toSet() else info.signatures.orEmpty().toSet()

    private fun verify(file: File): String? {
        val root = File(activity.cacheDir.canonicalFile, "apk-updates")
        if (!file.isFile || file.canonicalFile != File(root, file.name)) return "invalid_file"
        val apk = manager.getPackageArchiveInfo(file.path, flags) ?: return "invalid_file"
        val current = installed()
        if (apk.packageName != activity.packageName) return "package_mismatch"
        if (PackageInfoCompat.getLongVersionCode(apk) <= PackageInfoCompat.getLongVersionCode(current)) return "version_downgrade"
        val signers = signatures(apk)
        if (signers.isEmpty() || signers != signatures(current)) return "signature_mismatch"
        return null
    }

    private fun launch(result: MethodChannel.Result, intent: () -> Intent) {
        activity.runOnUiThread {
            try {
                activity.startActivity(intent().addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                result.success(true)
            } catch (_: Exception) {
                result.error("install_launch_failed", "无法打开系统设置或安装器", null)
            }
        }
    }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "com.coveplayer.app/apk_update", io.flutter.plugin.common.StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "getDeviceInfo" -> {
                        val current = installed()
                        result.success(mapOf(
                            "supportedAbis" to Build.SUPPORTED_ABIS.toList(),
                            "cacheDir" to activity.cacheDir.path,
                            "versionCode" to PackageInfoCompat.getLongVersionCode(current),
                            "versionName" to current.versionName,
                            "canRequestPackageInstalls" to allowed()
                        ))
                    }
                    "openUnknownSourcesSettings" -> {
                        if (allowed()) result.success(null) else launch(result) {
                            Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:" + activity.packageName))
                        }
                    }
                    "verifyApk", "installApk" -> {
                        val name = call.argument<String>("fileName").orEmpty()
                        require(Regex("[0-9a-f]{64}\\.apk").matches(name))
                        val file = File(activity.cacheDir, "apk-updates/" + name)
                        val error = verify(file)
                        if (error != null) {
                            result.error(error, null, null)
                            return@setMethodCallHandler
                        }
                        if (call.method == "installApk") launch(result) {
                            val uri = FileProvider.getUriForFile(activity, activity.packageName + ".apk_update", file)
                            Intent(Intent.ACTION_VIEW)
                                .setDataAndType(uri, "application/vnd.android.package-archive")
                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        } else result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                result.error("invalid_file", null, null)
            }
        }
    }
}
