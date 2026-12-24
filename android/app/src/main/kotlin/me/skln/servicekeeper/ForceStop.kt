package me.skln.servicekeeper

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build

/**
 * Finds the app that last force-stopped Service Keeper. Android records only the number of the
 * process that did it, so its name can be looked up for as long as that process keeps running.
 */
object ForceStop {
    internal data class Stop(val timeMs: Long, val pid: Int)

    // Stopping the app from Android's own screens is the user's choice, not a problem to report.
    private val USER_SCREENS = setOf("com.android.settings", "com.android.systemui")

    private val exitRe = Regex("""due to from pid (\d+)""")
    private val logRe = Regex("""^\s*(\d+)\.(\d{3})\s.*Force stopping (\S+) .*from pid (\d+)""")
    private val elapsedRe = Regex("""^(?:(?:(\d+)-)?(\d+):)?(\d+):(\d+)$""")

    /** Null if there was no such stop since this version was installed. Blocking, needs Shizuku. */
    fun last(context: Context): Map<String, Any?>? {
        val pm = context.packageManager
        val since = pm.getPackageInfo(context.packageName, 0).lastUpdateTime
        val stop = (fromExits(context) + fromLog(context.packageName))
            .filter { it.timeMs > since }
            .maxByOrNull { it.timeMs } ?: return null
        val process = ShizukuExecutor.exec("ps -o ELAPSED=,NAME= -p ${stop.pid}")
            ?.let { processAt(it, stop.timeMs, System.currentTimeMillis()) }
        val pkg = process?.substringBefore(':')
        if (pkg in USER_SCREENS) return null
        val app = try { pm.getApplicationInfo(pkg!!, 0) } catch (_: Exception) { null }
        return mapOf(
            "time" to stop.timeMs,
            "name" to (app?.let { pm.getApplicationLabel(it).toString() } ?: process),
            "packageName" to app?.packageName?.takeIf { pm.getLaunchIntentForPackage(it) != null },
        )
    }

    private fun fromExits(context: Context): List<Stop> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return emptyList()
        return context.getSystemService(ActivityManager::class.java)
            .getHistoricalProcessExitReasons(null, 0, 0)
            .filter { it.reason == ApplicationExitInfo.REASON_USER_REQUESTED }
            .mapNotNull { exit -> stopperPid(exit.description)?.let { Stop(exit.timestamp, it) } }
    }

    /** The exit records miss a stop that came while the app was not running, such as after an update. */
    private fun fromLog(packageName: String): List<Stop> =
        ShizukuExecutor.exec(
            "logcat -d -b system -v epoch -s ActivityManager:I | grep -F 'Force stopping $packageName '"
        )?.lines()?.mapNotNull { parseLogLine(it, packageName) }.orEmpty()

    internal fun stopperPid(description: String?): Int? =
        description?.let { exitRe.find(it) }?.groupValues?.get(1)?.toIntOrNull()

    internal fun parseLogLine(line: String, packageName: String): Stop? {
        val (seconds, millis, pkg, pid) = logRe.find(line)?.destructured ?: return null
        return if (pkg == packageName) Stop("$seconds$millis".toLong(), pid.toInt()) else null
    }

    /** Name from `ps`, or null if that process started after the stop and only reuses the number. */
    internal fun processAt(ps: String, stopMs: Long, nowMs: Long): String? {
        val (elapsed, name) = ps.trim().split(Regex("""\s+"""), limit = 2)
            .takeIf { it.size == 2 } ?: return null
        val (days, hours, minutes, seconds) = elapsedRe.find(elapsed)?.destructured ?: return null
        fun n(value: String) = value.toLongOrNull() ?: 0
        val ageMs = (((n(days) * 24 + n(hours)) * 60 + n(minutes)) * 60 + n(seconds)) * 1000
        return name.takeIf { nowMs - ageMs <= stopMs + 1000 }
    }
}
