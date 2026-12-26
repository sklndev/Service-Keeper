package me.skln.servicekeeper

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import android.os.SystemClock

/**
 * Remembers when Service Keeper itself was not watching. The foreground service leaves a heartbeat,
 * and on its next start the silence since the last one becomes a gap the app can show.
 */
object KeeperGaps {
    // Own file: a heartbeat every minute must not rewrite Flutter's whole preferences block.
    private const val FILE = "keeper_heartbeat"
    private const val BEAT = "beat"
    // Read by the Flutter app, one "from,to,reason" per gap in epoch milliseconds.
    private const val KEY = "flutter.keeper_gaps"
    private const val MAX_GAPS = 200
    private const val SHORTEST_MS = 60_000L

    fun beat(context: Context) {
        context.getSharedPreferences(FILE, Context.MODE_PRIVATE)
            .edit().putLong(BEAT, System.currentTimeMillis()).apply()
    }

    /** Call when the foreground service starts, before the first new heartbeat. */
    fun onStart(context: Context) {
        val now = System.currentTimeMillis()
        val last = context.getSharedPreferences(FILE, Context.MODE_PRIVATE).getLong(BEAT, 0)
        beat(context)
        if (last <= 0 || last >= now) return
        val booted = now - SystemClock.elapsedRealtime()
        val exit = try { exitSince(context, last) } catch (_: Exception) { null }
        val gap = gap(last, now, booted, exit) ?: return
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString(KEY, appended(prefs.getString(KEY, null), gap)).apply()
    }

    /** When and why Android ended this app's process, if it kept a record. */
    private fun exitSince(context: Context, last: Long): Pair<Long, String>? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return null
        return context.getSystemService(ActivityManager::class.java)
            .getHistoricalProcessExitReasons(null, 0, 10)
            .filter { it.processName == context.packageName && it.timestamp >= last }
            .minByOrNull { it.timestamp }
            ?.let { it.timestamp to reason(it.reason) }
    }

    private fun reason(code: Int): String = when (code) {
        ApplicationExitInfo.REASON_USER_REQUESTED, ApplicationExitInfo.REASON_USER_STOPPED -> "stopped"
        ApplicationExitInfo.REASON_LOW_MEMORY -> "memory"
        ApplicationExitInfo.REASON_CRASH, ApplicationExitInfo.REASON_CRASH_NATIVE,
        ApplicationExitInfo.REASON_ANR -> "crash"
        else -> if (code == 16) "update" else "system" // 16 is REASON_PACKAGE_UPDATED, API 34
    }

    /**
     * The heartbeat pauses while the phone sleeps, so Android's own record of the exit is the better
     * start. Null when the gap is too short to matter.
     */
    internal fun gap(last: Long, now: Long, booted: Long, exit: Pair<Long, String>?): String? {
        val from = exit?.first?.coerceIn(last, now) ?: last
        if (now - from < SHORTEST_MS) return null
        val why = exit?.second ?: if (last < booted) "off" else "unknown"
        return "$from,$now,$why"
    }

    internal fun appended(raw: String?, gap: String): String =
        (raw.orEmpty().split('\n').filter { it.isNotEmpty() } + gap).takeLast(MAX_GAPS).joinToString("\n")
}
