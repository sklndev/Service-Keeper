package me.skln.servicekeeper

import android.content.Context

/** What became of an automatic app relaunch. A [heldBecause] outcome is queued for later. */
internal enum class Relaunch(val heldBecause: String? = null) {
    LAUNCHED,
    FAILED,
    POSTPONED("postponed by you"),
    CANCELLED("cancelled by you"),
    MEDIA("media is playing"),
}

/**
 * Apps the user does not want relaunched right now. A postponed app is free again after
 * [POSTPONE_MS], a cancelled one once the service that asked for it runs again, the user
 * restarts it, or the phone reboots. Stored, because the system often kills this process.
 */
internal object RelaunchHolds {
    private const val POSTPONE_MS = 15 * 60_000L
    private const val CANCELLED_UNTIL = Long.MAX_VALUE

    private fun prefs(context: Context) =
        context.getSharedPreferences("relaunch_holds", Context.MODE_PRIVATE)

    fun hold(context: Context, pkg: String, cls: String, choice: Relaunch) {
        val until = if (choice == Relaunch.CANCELLED) CANCELLED_UNTIL
                    else System.currentTimeMillis() + POSTPONE_MS
        prefs(context).edit().putString(pkg, "$until $cls").apply()
    }

    fun of(context: Context, pkg: String): Relaunch? =
        parse(prefs(context).getString(pkg, null), System.currentTimeMillis())

    internal fun parse(value: String?, now: Long): Relaunch? {
        val until = value?.substringBefore(' ')?.toLongOrNull() ?: return null
        return when {
            until == CANCELLED_UNTIL -> Relaunch.CANCELLED
            // The upper limit ends the hold if the clock was set back.
            until - now in 1..POSTPONE_MS -> Relaunch.POSTPONED
            else -> null
        }
    }

    fun onServiceRan(context: Context, pkg: String, cls: String) {
        if (prefs(context).getString(pkg, null)?.substringAfter(' ') == cls) clear(context, pkg)
    }

    fun clear(context: Context, pkg: String) = prefs(context).edit().remove(pkg).apply()

    fun clearAll(context: Context) = prefs(context).edit().clear().apply()
}
