package me.skln.servicekeeper

import android.content.Context

/** The user's answer to the relaunch countdown. */
internal enum class RelaunchAnswer { NOW, POSTPONED, CANCELLED }

/**
 * Apps the user does not want relaunched right now. A postponed app is free again after
 * [POSTPONE_MS], a cancelled one once one of its stopped services runs again, the user
 * restarts it, or the phone reboots. Stored, because the system often kills this process.
 */
internal object RelaunchHolds {
    private const val POSTPONE_MS = 15 * 60_000L
    private const val CANCELLED_UNTIL = Long.MAX_VALUE

    private fun prefs(context: Context) =
        context.getSharedPreferences("relaunch_holds", Context.MODE_PRIVATE)

    fun hold(context: Context, pkg: String, classes: List<String>, answer: RelaunchAnswer) {
        val until = if (answer == RelaunchAnswer.CANCELLED) CANCELLED_UNTIL
                    else System.currentTimeMillis() + POSTPONE_MS
        prefs(context).edit().putString(pkg, "$until ${classes.joinToString(" ")}").apply()
    }

    fun isHeld(context: Context, pkg: String): Boolean =
        isActive(prefs(context).getString(pkg, null), System.currentTimeMillis())

    internal fun isActive(value: String?, now: Long): Boolean {
        val until = value?.substringBefore(' ')?.toLongOrNull() ?: return false
        // The upper limit ends a postponement if the clock was set back.
        return until == CANCELLED_UNTIL || until - now in 1..POSTPONE_MS
    }

    fun onServiceRan(context: Context, pkg: String, cls: String) {
        val classes = prefs(context).getString(pkg, null)?.split(' ')?.drop(1) ?: return
        if (cls in classes) clear(context, pkg)
    }

    fun clear(context: Context, pkg: String) = prefs(context).edit().remove(pkg).apply()

    fun clearAll(context: Context) = prefs(context).edit().clear().apply()
}
