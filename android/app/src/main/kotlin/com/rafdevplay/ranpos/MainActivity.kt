package com.rafdevplay.ranpos

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ranpos/storage",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "sharedStorageRoot" -> {
                    result.success(Environment.getExternalStorageDirectory().absolutePath)
                }
                "canWriteSharedStorage" -> {
                    val canWrite = if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
                        true
                    } else {
                        Environment.isExternalStorageManager()
                    }
                    result.success(canWrite)
                }
                "openManageStorageSettings" -> {
                    openManageStorageSettings()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun openManageStorageSettings() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        try {
            startActivity(
                Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION).apply {
                    data = Uri.parse("package:$packageName")
                },
            )
        } catch (e: Exception) {
            try {
                startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
            } catch (e: Exception) {
                // No settings page available on this device; nothing to open.
            }
        }
    }
}
