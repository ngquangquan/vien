package com.quarnstudio.vien

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class ReminderRescheduleJobService : JobService() {

    companion object {
        const val CHANNEL_NAME = "com.quarnstudio.vien/reminder_reschedule"
        const val JOB_ID_PERIODIC = 9001
        const val JOB_ID_REFILL = 9002
        private const val PERIODIC_INTERVAL_MS = 6L * 60L * 60L * 1000L
        private const val REFILL_WINDOW_MS = 15L * 60L * 1000L
        private const val MIN_REFILL_DELAY_MS = 60_000L
        private const val ENGINE_TIMEOUT_MS = 45_000L

        fun handleSyncBackgroundJobs(
            context: Context,
            call: MethodCall,
            result: MethodChannel.Result,
        ) {
            val enabled = call.argument<Boolean>("enabled") ?: false
            val refillDelayMs = call.argument<Number>("refillDelayMs")?.toLong()
            if (enabled) {
                schedulePeriodic(context)
                if (refillDelayMs != null && refillDelayMs > 0L) {
                    scheduleOneShotRefill(context, refillDelayMs)
                }
            } else {
                cancelAll(context)
            }
            result.success(null)
        }

        fun schedulePeriodic(context: Context) {
            val scheduler =
                context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler ?: return
            val alreadyScheduled = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                scheduler.getPendingJob(JOB_ID_PERIODIC) != null
            } else {
                scheduler.allPendingJobs.any { it.id == JOB_ID_PERIODIC }
            }
            if (alreadyScheduled) return

            val component = ComponentName(context, ReminderRescheduleJobService::class.java)
            val jobInfo = JobInfo.Builder(JOB_ID_PERIODIC, component)
                .setPeriodic(PERIODIC_INTERVAL_MS)
                .setPersisted(true)
                .build()
            scheduler.schedule(jobInfo)
        }

        fun scheduleOneShotRefill(context: Context, delayMs: Long) {
            val scheduler =
                context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler ?: return
            val safeDelay = maxOf(delayMs, MIN_REFILL_DELAY_MS)
            val component = ComponentName(context, ReminderRescheduleJobService::class.java)
            val jobInfo = JobInfo.Builder(JOB_ID_REFILL, component)
                .setMinimumLatency(safeDelay)
                .setOverrideDeadline(safeDelay + REFILL_WINDOW_MS)
                .setPersisted(true)
                .build()
            scheduler.schedule(jobInfo)
        }

        fun cancelAll(context: Context) {
            val scheduler =
                context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler ?: return
            scheduler.cancel(JOB_ID_PERIODIC)
            scheduler.cancel(JOB_ID_REFILL)
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var flutterEngine: FlutterEngine? = null
    private var timeoutRunnable: Runnable? = null
    private var isFinished = false

    override fun onStartJob(params: JobParameters): Boolean {
        if (MainActivity.isForeground) {
            return false
        }

        isFinished = false
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(applicationContext)
            loader.ensureInitializationComplete(applicationContext, null)

            val engine = FlutterEngine(applicationContext)
            flutterEngine = engine

            MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL_NAME)
                .setMethodCallHandler { call, result ->
                    when (call.method) {
                        "syncBackgroundJobs" -> {
                            handleSyncBackgroundJobs(applicationContext, call, result)
                        }
                        "complete" -> {
                            result.success(null)
                            finishJob(params, needsReschedule = false)
                        }
                        else -> result.notImplemented()
                    }
                }

            val timeout = Runnable {
                finishJob(params, needsReschedule = true)
            }
            timeoutRunnable = timeout
            mainHandler.postDelayed(timeout, ENGINE_TIMEOUT_MS)

            val entrypoint = DartExecutor.DartEntrypoint(
                loader.findAppBundlePath(),
                "backgroundRescheduleReminders",
            )
            engine.dartExecutor.executeDartEntrypoint(entrypoint)
            return true
        } catch (_: Throwable) {
            cleanupEngine()
            return false
        }
    }

    override fun onStopJob(params: JobParameters): Boolean {
        isFinished = true
        cleanupEngine()
        return true
    }

    private fun finishJob(params: JobParameters, needsReschedule: Boolean) {
        mainHandler.post {
            if (isFinished) return@post
            isFinished = true
            cleanupEngine()
            jobFinished(params, needsReschedule)
        }
    }

    private fun cleanupEngine() {
        timeoutRunnable?.let { mainHandler.removeCallbacks(it) }
        timeoutRunnable = null
        flutterEngine?.destroy()
        flutterEngine = null
    }
}
