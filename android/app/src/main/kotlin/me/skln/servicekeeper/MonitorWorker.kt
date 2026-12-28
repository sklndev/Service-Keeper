package me.skln.servicekeeper

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.SharedPreferences
import androidx.core.app.NotificationCompat
import androidx.work.*
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.TimeUnit

class MonitorWorker(context: Context, params: WorkerParameters) :
    Worker(context, params) {

    companion object {
        const val LAST_CHECK_KEY = "flutter.last_interval_check"
        const val CHECKS_ON_KEY = "flutter.global_interval_enabled"

        private const val GROUP_KEY = "me.skln.servicekeeper.RESTARTS"
        private const val SUMMARY_ID = 999
        private var notifId = 1000

        fun schedule(context: Context, workTag: String, intervalMinutes: Long, inputData: Data) {
            val request = PeriodicWorkRequestBuilder<MonitorWorker>(
                intervalMinutes, TimeUnit.MINUTES
            )
                .addTag(workTag)
                .setInputData(inputData)
                .setConstraints(Constraints.NONE)
                .build()

            WorkManager.getInstance(context).enqueueUniquePeriodicWork(
                workTag,
                ExistingPeriodicWorkPolicy.UPDATE,
                request
            )
        }

        fun scheduleOnce(context: Context, workTag: String, delayMinutes: Long, inputData: Data) {
            val request = OneTimeWorkRequestBuilder<MonitorWorker>()
                .addTag(workTag)
                .setInputData(inputData)
                .setInitialDelay(delayMinutes, TimeUnit.MINUTES)
                .build()

            WorkManager.getInstance(context).enqueueUniqueWork(
                "${workTag}_once",
                ExistingWorkPolicy.REPLACE,
                request
            )
        }

        fun cancel(context: Context, workTag: String) {
            WorkManager.getInstance(context).cancelAllWorkByTag(workTag)
        }

        /** Checks every watched service now. Returns how many. */
        fun runNowForAll(context: Context): Int {
            val raw = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .getString(SERVICES_KEY, null) ?: return 0
            var count = 0
            try {
                val arr = org.json.JSONArray(raw)
                for (i in 0 until arr.length()) {
                    val obj = arr.getJSONObject(i)
                    if (!obj.optBoolean("enabled", true)) continue
                    val pkg = obj.getString("packageName")
                    val cls = obj.getString("serviceClass")
                    runNow(context, "${pkg}_${cls.replace('.', '_')}", dataFor(obj, selfChain = false))
                    count++
                }
            } catch (_: Exception) {
                // Those before it are on their way.
            }
            return count
        }

        fun runNow(context: Context, workTag: String, inputData: Data) {
            val request = OneTimeWorkRequestBuilder<MonitorWorker>()
                .addTag(workTag)
                .setInputData(inputData)
                .build()

            WorkManager.getInstance(context).enqueueUniqueWork(
                "${workTag}_now",
                ExistingWorkPolicy.REPLACE,
                request
            )
        }

        private fun scheduledChecksOn(context: Context) =
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .getBoolean(CHECKS_ON_KEY, true)

        private fun dataFor(obj: org.json.JSONObject, selfChain: Boolean): Data {
            val label = obj.getString("displayLabel")
            return Data.Builder()
                .putString("packageName", obj.getString("packageName"))
                .putString("serviceClass", obj.getString("serviceClass"))
                .putString("displayLabel", label)
                .putString("appName", obj.optString("appName", label))
                .putLong("intervalMinutes", obj.optInt("intervalMinutes", 15).toLong())
                .putBoolean("selfChain", selfChain)
                .putBoolean("appRestartEnabled", obj.optBoolean("appRestartEnabled", false))
                .build()
        }

        fun scheduleAllFromPrefs(context: Context) {
            if (!scheduledChecksOn(context)) return
            val prefs: SharedPreferences =
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(SERVICES_KEY, null) ?: return
            try {
                val arr = JSONArray(raw)
                for (i in 0 until arr.length()) {
                    val obj = arr.getJSONObject(i)
                    if (!obj.optBoolean("enabled", true)) continue
                    val pkg = obj.getString("packageName")
                    val cls = obj.getString("serviceClass")
                    val interval = obj.optInt("intervalMinutes", 15).toLong()
                    val tag = "${pkg}_${cls.replace('.', '_')}"
                    val data = dataFor(obj, selfChain = interval < 15)

                    if (interval >= 15) {
                        schedule(context, tag, interval, data)
                    } else {
                        scheduleOnce(context, tag, interval, data)
                    }
                }
            } catch (_: Exception) { }
        }
    }

    override fun doWork(): Result {
        val pkg = inputData.getString("packageName") ?: return Result.failure()
        val cls = inputData.getString("serviceClass") ?: return Result.failure()
        val label = inputData.getString("displayLabel") ?: pkg
        val appName = inputData.getString("appName") ?: label
        val selfChain = inputData.getBoolean("selfChain", false)
        val intervalMinutes = inputData.getLong("intervalMinutes", 15L)
        val appRestartEnabled = inputData.getBoolean("appRestartEnabled", false)

        if (!ShizukuExecutor.isReady()) return Result.retry()

        val running = ShizukuExecutor.isServiceRunning(pkg, cls)
        // The persistent notification says when this last happened.
        // Once a minute is enough, however many services are checked in it.
        val checked = applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        if (now / 60_000 != checked.getLong(LAST_CHECK_KEY, 0) / 60_000) {
            checked.edit().putLong(LAST_CHECK_KEY, now).apply()
        }
        if (!running && appRestartEnabled) RelaunchHolds.forgetUseless(applicationContext, pkg, cls)
        if (running) {
            RelaunchHolds.onServiceRan(applicationContext, pkg, cls)
        } else if (!UnstartableServices.contains(applicationContext, pkg, cls, appRestartEnabled)) {
            appendAuditEvent(
                pkg,
                cls,
                label,
                "DETECTED_STOPPED",
                "AUTOMATIC",
                "Worker check detected service stopped (interval: ${intervalMinutes} min)"
            )
            appendAuditEvent(
                pkg,
                cls,
                label,
                "RESTART_ATTEMPTED",
                "AUTOMATIC",
                "Worker restart attempt (app restart fallback: ${if (appRestartEnabled) "on" else "off"})"
            )
            val notifEnabled = notificationsEnabledFor(pkg, cls)
            val service = PendingRelaunchQueue.Entry(pkg, cls, label, notifEnabled)
            val start = ShizukuExecutor.startServiceDetailed(applicationContext, service, appRestartEnabled)
            if (start.ok) {
                appendAuditEvent(pkg, cls, label, "RESTART_SUCCESS", "AUTOMATIC", start.detail)
                if (notifEnabled) {
                    sendNotification(appName, applicationContext.appString(R.string.service_restarted))
                }
            } else {
                appendAuditEvent(pkg, cls, label, "RESTART_FAILED", "AUTOMATIC", start.detail)
            }
        }

        // Self-chain for sub-15-min intervals
        if (selfChain && scheduledChecksOn(applicationContext)) {
            val tag = "${pkg}_${cls.replace('.', '_')}"
            scheduleOnce(applicationContext, tag, intervalMinutes, inputData)
        }

        return Result.success()
    }

    private fun notificationsEnabledFor(pkg: String, cls: String): Boolean {
        return try {
            val prefs = applicationContext.getSharedPreferences(PREFS_NAME, android.content.Context.MODE_PRIVATE)
            val arr = org.json.JSONArray(prefs.getString(SERVICES_KEY, "[]"))
            for (i in 0 until arr.length()) {
                val obj = arr.getJSONObject(i)
                if (obj.getString("packageName") == pkg && obj.getString("serviceClass") == cls) {
                    return obj.optBoolean("notificationsEnabled", true)
                }
            }
            true
        } catch (_: Exception) { true }
    }

    private fun appendAuditEvent(
        pkg: String, cls: String, lbl: String,
        evt: String, trg: String, notes: String?
    ) {
        AuditQueue.append(applicationContext, pkg, cls, lbl, evt, trg, notes)
    }

    private fun sendNotification(title: String, text: String) {
        val nm = applicationContext.getSystemService(Context.NOTIFICATION_SERVICE)
            as NotificationManager

        val channel = NotificationChannel(
            RESTART_CHANNEL_ID, applicationContext.appString(R.string.service_restarts), NotificationManager.IMPORTANCE_DEFAULT
        ).apply { description = applicationContext.appString(R.string.service_restart_notifications) }
        nm.createNotificationChannel(channel)

        val tapIntent = android.app.PendingIntent.getActivity(
            applicationContext, notifId,
            android.content.Intent(applicationContext, MainActivity::class.java).apply {
                flags = android.content.Intent.FLAG_ACTIVITY_NEW_TASK or android.content.Intent.FLAG_ACTIVITY_CLEAR_TOP
            },
            android.app.PendingIntent.FLAG_IMMUTABLE or android.app.PendingIntent.FLAG_UPDATE_CURRENT
        )
        val notif = NotificationCompat.Builder(applicationContext, RESTART_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_keeper)
            .setContentTitle(title)
            .setContentText(text)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setContentIntent(tapIntent)
            .setAutoCancel(true)
            .setGroup(GROUP_KEY)
            .build()

        nm.notify(notifId++, notif)

        val summary = NotificationCompat.Builder(applicationContext, RESTART_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_keeper)
            .setContentTitle(applicationContext.appString(R.string.app_name))
            .setContentText(applicationContext.appString(R.string.service_restarts))
            .setGroup(GROUP_KEY)
            .setGroupSummary(true)
            .setAutoCancel(true)
            .build()
        nm.notify(SUMMARY_ID, summary)
    }
}
