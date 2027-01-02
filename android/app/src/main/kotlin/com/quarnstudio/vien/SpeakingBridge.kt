package com.quarnstudio.vien

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

class SpeakingBridge(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "com.quarnstudio.vien/speaking"
        const val REQUEST_CODE_RECORD_AUDIO = 9101
    }

    private val context: Context = activity.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private val recordingFile = File(context.cacheDir, "shadowing_rec.m4a")

    private var mediaRecorder: MediaRecorder? = null
    private var mediaPlayer: MediaPlayer? = null
    private var speechRecognizer: SpeechRecognizer? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var lastRmsEmitMs: Long = 0L
    private var amplitudeRunnable: Runnable? = null

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getCapabilities" -> {
                val hasPerm = ContextCompat.checkSelfPermission(
                    context,
                    Manifest.permission.RECORD_AUDIO,
                ) == PackageManager.PERMISSION_GRANTED
                val canRecognize = SpeechRecognizer.isRecognitionAvailable(context)
                result.success(
                    mapOf(
                        "canRecord" to true,
                        "canRecognize" to canRecognize,
                        "hasPermission" to hasPerm,
                    ),
                )
            }

            "requestMicPermission" -> {
                val granted = ContextCompat.checkSelfPermission(
                    context,
                    Manifest.permission.RECORD_AUDIO,
                ) == PackageManager.PERMISSION_GRANTED
                if (granted) {
                    result.success(true)
                } else {
                    pendingPermissionResult?.error("CANCELLED", "Superseded", null)
                    pendingPermissionResult = result
                    ActivityCompat.requestPermissions(
                        activity,
                        arrayOf(Manifest.permission.RECORD_AUDIO),
                        REQUEST_CODE_RECORD_AUDIO,
                    )
                }
            }

            "startRecording" -> startRecording(result)
            "stopRecording" -> stopRecording(result)
            "playRecording" -> playRecording(result)
            "stopPlayback" -> {
                stopPlaybackInternal()
                result.success(null)
            }

            "startListening" -> {
                val locale = call.argument<String>("locale") ?: "en-US"
                startListening(locale, result)
            }

            "stopListening" -> {
                stopListeningInternal()
                result.success(null)
            }

            else -> result.notImplemented()
        }
    }

    fun onRequestPermissionsResult(
        requestCode: Int,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQUEST_CODE_RECORD_AUDIO) return false
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        pendingPermissionResult?.success(granted)
        pendingPermissionResult = null
        return true
    }

    private fun startRecording(result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.RECORD_AUDIO,
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            result.error("PERMISSION_DENIED", "Microphone permission required", null)
            return
        }

        try {
            stopPlaybackInternal()
            releaseRecorder()

            val recorder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                MediaRecorder(context)
            } else {
                @Suppress("DEPRECATION")
                MediaRecorder()
            }

            recorder.apply {
                setAudioSource(MediaRecorder.AudioSource.MIC)
                setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                setAudioSamplingRate(44100)
                setAudioEncodingBitRate(96000)
                setOutputFile(recordingFile.absolutePath)
                prepare()
                start()
            }
            mediaRecorder = recorder
            startAmplitudePolling()
            result.success(recordingFile.absolutePath)
        } catch (e: Exception) {
            releaseRecorder()
            result.error("RECORD_ERROR", e.message, null)
        }
    }

    private fun stopRecording(result: MethodChannel.Result) {
        stopAmplitudePolling()
        try {
            mediaRecorder?.let { recorder ->
                try {
                    recorder.stop()
                } catch (_: RuntimeException) {
                    // Ignore short-recording stop failures
                }
            }
            releaseRecorder()
            result.success(recordingFile.exists() && recordingFile.length() > 0L)
        } catch (e: Exception) {
            releaseRecorder()
            result.error("STOP_RECORD_ERROR", e.message, null)
        }
    }

    private fun playRecording(result: MethodChannel.Result) {
        if (!recordingFile.exists() || recordingFile.length() == 0L) {
            result.error("NO_RECORDING", "No recorded audio file found", null)
            return
        }
        try {
            stopPlaybackInternal()
            val player = MediaPlayer().apply {
                setDataSource(recordingFile.absolutePath)
                setOnCompletionListener {
                    stopPlaybackInternal()
                    mainHandler.post {
                        channel.invokeMethod("onPlaybackComplete", null)
                    }
                }
                setOnErrorListener { _, _, _ ->
                    stopPlaybackInternal()
                    mainHandler.post {
                        channel.invokeMethod("onPlaybackComplete", null)
                    }
                    true
                }
                prepare()
                start()
            }
            mediaPlayer = player
            result.success(null)
        } catch (e: Exception) {
            stopPlaybackInternal()
            result.error("PLAY_ERROR", e.message, null)
        }
    }

    private fun startListening(locale: String, result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.RECORD_AUDIO,
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            result.error("PERMISSION_DENIED", "Microphone permission required", null)
            return
        }

        mainHandler.post {
            try {
                if (!SpeechRecognizer.isRecognitionAvailable(context)) {
                    result.error("STT_UNAVAILABLE", "Speech recognition unavailable", null)
                    return@post
                }

                speechRecognizer?.destroy()
                val recognizer = SpeechRecognizer.createSpeechRecognizer(context)
                recognizer.setRecognitionListener(object : RecognitionListener {
                    override fun onReadyForSpeech(params: Bundle?) {}
                    override fun onBeginningOfSpeech() {}
                    override fun onRmsChanged(rmsdB: Float) {
                        val now = System.currentTimeMillis()
                        if (now - lastRmsEmitMs < 80L) return
                        lastRmsEmitMs = now
                        val normalized = ((rmsdB + 2.0f) / 12.0f).coerceIn(0f, 1f)
                        channel.invokeMethod("onMicLevel", normalized.toDouble())
                    }
                    override fun onBufferReceived(buffer: ByteArray?) {}
                    override fun onEndOfSpeech() {}
                    override fun onEvent(eventType: Int, params: Bundle?) {}

                    override fun onPartialResults(partialResults: Bundle?) {
                        val matches = partialResults?.getStringArrayList(
                            SpeechRecognizer.RESULTS_RECOGNITION,
                        )
                        val text = matches?.firstOrNull().orEmpty()
                        if (text.isNotEmpty()) {
                            channel.invokeMethod("onSpeechPartial", text)
                        }
                    }

                    override fun onResults(results: Bundle?) {
                        val matches = results?.getStringArrayList(
                            SpeechRecognizer.RESULTS_RECOGNITION,
                        )
                        val text = matches?.firstOrNull().orEmpty()
                        channel.invokeMethod("onSpeechResult", text)
                    }

                    override fun onError(error: Int) {
                        channel.invokeMethod("onSpeechError", error.toString())
                    }
                })
                speechRecognizer = recognizer

                val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                    putExtra(
                        RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                        RecognizerIntent.LANGUAGE_MODEL_FREE_FORM,
                    )
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE, locale)
                    putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                    putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
                }
                recognizer.startListening(intent)
                result.success(null)
            } catch (e: Exception) {
                result.error("STT_ERROR", e.message, null)
            }
        }
    }

    private fun stopListeningInternal() {
        mainHandler.post {
            try {
                speechRecognizer?.stopListening()
            } catch (_: Exception) {}
        }
    }

    private fun startAmplitudePolling() {
        stopAmplitudePolling()
        val runnable = object : Runnable {
            override fun run() {
                val rec = mediaRecorder ?: return
                try {
                    val amp = rec.maxAmplitude
                    val normalized = (amp / 16000.0).coerceIn(0.0, 1.0)
                    channel.invokeMethod("onMicLevel", normalized)
                } catch (_: Exception) {
                    return
                }
                mainHandler.postDelayed(this, 100L)
            }
        }
        amplitudeRunnable = runnable
        mainHandler.postDelayed(runnable, 100L)
    }

    private fun stopAmplitudePolling() {
        amplitudeRunnable?.let { mainHandler.removeCallbacks(it) }
        amplitudeRunnable = null
    }

    private fun releaseRecorder() {
        stopAmplitudePolling()
        try {
            mediaRecorder?.release()
        } catch (_: Exception) {}
        mediaRecorder = null
    }

    private fun stopPlaybackInternal() {
        try {
            mediaPlayer?.stop()
        } catch (_: Exception) {}
        try {
            mediaPlayer?.release()
        } catch (_: Exception) {}
        mediaPlayer = null
    }

    fun dispose() {
        releaseRecorder()
        stopPlaybackInternal()
        mainHandler.post {
            try {
                speechRecognizer?.destroy()
            } catch (_: Exception) {}
            speechRecognizer = null
        }
        channel.setMethodCallHandler(null)
    }
}
