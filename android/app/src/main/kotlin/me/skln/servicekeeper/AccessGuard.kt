package me.skln.servicekeeper

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager

/** False if the app, or the service in it, is gone or switched off. */
internal fun Context.isServiceAvailable(pkg: String, cls: String): Boolean = try {
    packageManager.getServiceInfo(ComponentName(pkg, cls), 0)
    true
} catch (_: PackageManager.NameNotFoundException) {
    false
}

/**
 * Stops Service Keeper from fighting whatever takes an access away again and again.
 * After [MOST] times within [WINDOW_MS] it leaves that one alone for [PAUSE_MS].
 */
internal class AccessGuard {
    enum class Answer { GO, LAST, WAIT }

    private val tries = mutableMapOf<String, List<Long>>()

    /** Call before putting [key] back. LAST means that this try is followed by a pause. */
    @Synchronized
    fun ask(key: String, now: Long): Answer {
        val past = tries[key].orEmpty()
        if (past.size >= MOST && now - past.last() < PAUSE_MS) return Answer.WAIT
        val recent = past.takeIf { it.size < MOST }.orEmpty().filter { now - it < WINDOW_MS } + now
        tries[key] = recent
        return if (recent.size >= MOST) Answer.LAST else Answer.GO
    }

    companion object {
        const val MOST = 3
        const val WINDOW_MS = 10 * 60_000L
        const val PAUSE_MS = 60 * 60_000L
    }
}

internal fun Context.isInstalled(pkg: String): Boolean = try {
    packageManager.getApplicationInfo(pkg, 0)
    true
} catch (_: PackageManager.NameNotFoundException) {
    false
}
