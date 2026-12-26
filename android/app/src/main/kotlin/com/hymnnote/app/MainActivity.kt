package com.hymnnote.app

import android.content.Intent
import android.os.Build
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Called from lib/services/update_platform.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hymn/app_update")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "installedBuild" -> result.success(installedBuild())
                        "apkPath" -> result.success(apkPath())
                        "install" -> {
                            openInstaller(File(call.arguments as String))
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("app_update", e.message, null)
                }
            }
    }

    private fun installedBuild(): Long {
        val info = packageManager.getPackageInfo(packageName, 0)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            return info.longVersionCode
        }
        @Suppress("DEPRECATION")
        return info.versionCode.toLong()
    }

    // The directory must match res/xml/update_paths.xml.
    private fun apkPath(): String {
        val directory = File(cacheDir, "update")
        directory.mkdirs()
        return File(directory, "update.apk").path
    }

    private fun openInstaller(apk: File) {
        // packageName is the applicationId, which differs from the namespace.
        // Throws for any file outside the shared directory.
        val uri = FileProvider.getUriForFile(this, "$packageName.update", apk)
        startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK
                )
        )
    }
}
