package com.example.my_new_app

import android.app.ActivityManager
import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "lecture_sync/device_capabilities"
        ).setMethodCallHandler { call, result ->
            if (call.method != "memoryInfo") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val activityManager =
                getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            val memoryInfo = ActivityManager.MemoryInfo()
            activityManager.getMemoryInfo(memoryInfo)
            result.success(
                mapOf(
                    "totalRamMb" to (memoryInfo.totalMem / (1024 * 1024)).toInt(),
                    "isLowRamDevice" to activityManager.isLowRamDevice
                )
            )
        }
    }
}
