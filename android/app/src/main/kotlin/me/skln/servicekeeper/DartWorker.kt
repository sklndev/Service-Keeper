package me.skln.servicekeeper

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import java.util.Calendar
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * Runs a job written in Dart ("backup" or "updates") while the app is closed, so the backup
 * format and the update check exist only once.
 */
class DartWorker(context: Context, params: WorkerParameters) : Worker(context, params) {
    companion object {
        const val CHANNEL = "me.skln.servicekeeper/shizuku"
        private const val HOUR = 21

        /** [every] is "daily", "weekly" (Mondays), or anything else for never. */
        fun schedule(context: Context, task: String, every: String) {
            val name = "dart_$task"
            val days = when (every) { "daily" -> 1L; "weekly" -> 7L; else -> 0L }
            val work = WorkManager.getInstance(context)
            if (days == 0L) {
                work.cancelUniqueWork(name)
                return
            }
            val request = PeriodicWorkRequestBuilder<DartWorker>(days, TimeUnit.DAYS)
                .setInitialDelay(untilNext(Calendar.getInstance(), weekly = days == 7L), TimeUnit.MILLISECONDS)
                .setInputData(workDataOf("task" to task))
                .setConstraints(
                    Constraints.Builder().setRequiredNetworkType(
                        if (task == "updates") NetworkType.CONNECTED else NetworkType.NOT_REQUIRED
                    ).build()
                )
                .build()
            work.enqueueUniquePeriodicWork(name, ExistingPeriodicWorkPolicy.CANCEL_AND_REENQUEUE, request)
        }

        internal fun untilNext(now: Calendar, weekly: Boolean): Long {
            val next = (now.clone() as Calendar).apply {
                set(Calendar.HOUR_OF_DAY, HOUR)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            while (!next.after(now) || (weekly && next.get(Calendar.DAY_OF_WEEK) != Calendar.MONDAY)) {
                next.add(Calendar.DAY_OF_MONTH, 1)
            }
            return next.timeInMillis - now.timeInMillis
        }
    }

    override fun doWork(): Result {
        val task = inputData.getString("task") ?: return Result.failure()
        val done = CountDownLatch(1)
        val main = Handler(Looper.getMainLooper())
        var engine: FlutterEngine? = null
        var ok = false
        main.post {
            try {
                val loader = FlutterInjector.instance().flutterLoader()
                loader.startInitialization(applicationContext)
                loader.ensureInitializationComplete(applicationContext, null)
                val running = FlutterEngine(applicationContext).also { engine = it }
                MethodChannel(running.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
                    if (call.method == "taskDone") {
                        ok = call.argument<Boolean>("ok") == true
                        result.success(null)
                        done.countDown()
                    } else if (!KeeperTools.handle(applicationContext, call, result)) {
                        result.notImplemented()
                    }
                }
                running.dartExecutor.executeDartEntrypoint(
                    DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "backgroundMain"), listOf(task)
                )
            } catch (_: Exception) {
                done.countDown()
            }
        }
        done.await(3, TimeUnit.MINUTES)
        main.post { engine?.destroy() }
        return if (ok) Result.success() else if (runAttemptCount < 2) Result.retry() else Result.failure()
    }
}
