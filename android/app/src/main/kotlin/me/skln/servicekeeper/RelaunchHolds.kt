package me.skln.servicekeeper

import android.content.Context

/** The user's answer to the relaunch countdown. */
internal enum class RelaunchAnswer { NOW, POSTPONED, CANCELLED }

/**
 * Apps the user does not want relaunched right now. A postponed app is free again after
 * [POSTPONE_MS], a cancelled one once one of its stopped services runs again, the user
 * restarts it, or the phone reboots. Stored, because the system often kills this process.
 *
 * Also remembers services that stayed stopped although their app was relaunched, such as
 * those that only run on demand. They cause no new relaunch for [USELESS_MS], or until
 * they run, the user restarts the app, or the phone reboots.
 */
internal object RelaunchHolds {
    private const val POSTPONE_MS = 15 * 60_000L
    internal const val USELESS_MS = 24 * 60 * 60_000L
    private const val CANCELLED_UNTIL = Long.MAX_VALUE

    private fun prefs(context: Context) =
        context.getSharedPreferences("relaunch_holds", Context.MODE_PRIVATE)

    fun hold(context: Context, pkg: String, classes: List<String>, answer: RelaunchAnswer) {
        val until = if (answer == RelaunchAnswer.CANCELLED) CANCELLED_UNTIL
                    else System.currentTimeMillis() + POSTPONE_MS
        prefs(context).edit().putString(pkg, "$until ${classes.joinToString(" ")}").apply()
    }

    fun relaunchWasUseless(context: Context, pkg: String, cls: String) =
        prefs(context).edit().putString("$pkg/$cls", "${System.currentTimeMillis() + USELESS_MS}").apply()

    fun isHeld(context: Context, pkg: String, cls: String): Boolean {
        val now = System.currentTimeMillis()
        return isActive(prefs(context).getString(pkg, null), now) ||
            isActive(prefs(context).getString("$pkg/$cls", null), now, USELESS_MS)
    }

    internal fun isActive(value: String?, now: Long, longest: Long = POSTPONE_MS): Boolean {
        val until = value?.substringBefore(' ')?.toLongOrNull() ?: return false
        // The upper limit ends a hold if the clock was set back.
        return until == CANCELLED_UNTIL || until - now in 1..longest
    }

    fun onServiceRan(context: Context, pkg: String, cls: String) {
        val prefs = prefs(context)
        val classes = prefs.getString(pkg, null)?.split(' ')?.drop(1).orEmpty()
        if (cls in classes) prefs.edit().remove(pkg).apply()
        if (prefs.contains("$pkg/$cls")) prefs.edit().remove("$pkg/$cls").apply()
    }

    fun clear(context: Context, pkg: String) {
        val prefs = prefs(context)
        val edit = prefs.edit()
        prefs.all.keys.filter { it == pkg || it.startsWith("$pkg/") }.forEach { edit.remove(it) }
        edit.apply()
    }

    fun clearAll(context: Context) = prefs(context).edit().clear().apply()
}
