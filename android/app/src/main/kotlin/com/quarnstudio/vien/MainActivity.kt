package com.quarnstudio.vien

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        @Volatile
        var isForeground: Boolean = false
    }

    private var speakingBridge: SpeakingBridge? = null

    override fun onResume() {
        super.onResume()
        isForeground = true
    }

    override fun onPause() {
        isForeground = false
        super.onPause()
    }

    override fun onDestroy() {
        speakingBridge?.dispose()
        speakingBridge = null
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (speakingBridge?.onRequestPermissionsResult(requestCode, grantResults) == true) {
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        speakingBridge?.dispose()
        speakingBridge = SpeakingBridge(this, flutterEngine.dartExecutor.binaryMessenger)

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
