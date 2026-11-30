package com.example.vien

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        @Volatile
        var isForeground: Boolean = false
    }

    override fun onResume() {
        super.onResume()
        isForeground = true
    }

    override fun onPause() {
        isForeground = false
        super.onPause()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ReminderRescheduleJobService.CHANNEL_NAME,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "syncBackgroundJobs" -> {
                    ReminderRescheduleJobService.handleSyncBackgroundJobs(
                        applicationContext,
                        call,
                        result,
                    )
                }
                else -> result.notImplemented()
            }
        }
    }
}
