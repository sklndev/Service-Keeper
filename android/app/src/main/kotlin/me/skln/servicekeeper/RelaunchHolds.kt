package me.skln.servicekeeper

import android.content.Context

/** The user's answer to the relaunch countdown. */
internal enum class RelaunchAnswer { NOW, POSTPONED, CANCELLED }

/**
 * Apps the user does not want relaunched right now. A snoozed app is free again after the
 * time that was picked, a cancelled one once one of its stopped services runs again, the user
 * restarts it, or the phone reboots. Stored, because the system often kills this process.
 *
 * Also remembers services that stayed stopped although their app was relaunched, such as
 * those that only run on demand. They cause no new relaunch for [USELESS_MS], or until
 * they run, the user restarts the app, or the phone reboots.
 */
internal object RelaunchHolds {
    /** Used by the main button and by swiping the countdown away. The longest one, see [isActive]. */
    const val DEFAULT_SNOOZE = 15
    val SHORT_SNOOZES = listOf(1, 2, 5, 10)
    private const val POSTPONE_MS = DEFAULT_SNOOZE * 60_000L
    internal const val USELESS_MS = 24 * 60 * 60_000L
    private const val CANCELLED_UNTIL = Long.MAX_VALUE

    private fun prefs(context: Context) =
        context.getSharedPreferences("relaunch_holds", Context.MODE_PRIVATE)

    /** Each app has its own end, so snoozing one never moves another's. */
    fun hold(context: Context, pkg: String, classes: List<String>, answer: RelaunchAnswer, minutes: Int = DEFAULT_SNOOZE) {
        val until = if (answer == RelaunchAnswer.CANCELLED) CANCELLED_UNTIL
                    else System.currentTimeMillis() + minutes.coerceIn(1, DEFAULT_SNOOZE) * 60_000L
        prefs(context).edit().putString(pkg, "$until ${classes.joinToString(" ")}").apply()
    }

    fun relaunchWasUseless(context: Context, pkg: String, cls: String) =
        prefs(context).edit().putString("$pkg/$cls", "${System.currentTimeMillis() + USELESS_MS}").apply()

    /** A scheduled check is there to open the app again, whatever the last try did. */
    fun forgetUseless(context: Context, pkg: String, cls: String) =
        prefs(context).edit().remove("$pkg/$cls").apply()

    fun wasUseless(context: Context, pkg: String, cls: String) =
        isActive(prefs(context).getString("$pkg/$cls", null), System.currentTimeMillis(), USELESS_MS)

    fun isHeld(context: Context, pkg: String, cls: String): Boolean =
        isActive(prefs(context).getString(pkg, null), System.currentTimeMillis()) ||
            wasUseless(context, pkg, cls)

    internal fun isActive(value: String?, now: Long, longest: Long = POSTPONE_MS): Boolean {
        val until = value?.substringBefore(' ')?.toLongOrNull() ?: return false
        // The upper limit ends a hold if the clock was set back.
        return until == CANCELLED_UNTIL || until - now in 1..longest
    }

    /** A cancel is over once the service runs again. A snooze lasts as long as the user said. */
    internal fun endsWhenRun(value: String?, cls: String): Boolean {
        val parts = value?.split(' ') ?: return false
        return parts[0].toLongOrNull() == CANCELLED_UNTIL && cls in parts.drop(1)
    }

    /** Services left alone until they run again, as "pkg/cls": cancelled, or given up on. */
    fun untilRun(context: Context): Set<String> =
        untilRun(prefs(context).all) + UnstartableServices.keys(context)

    internal fun untilRun(stored: Map<String, *>): Set<String> = stored.flatMap { (key, value) ->
        if ('/' in key) listOf(key)
        else value.toString().split(' ').drop(1).filter { endsWhenRun(value.toString(), it) }.map { "$key/$it" }
    }.toSet()

    fun onServiceRan(context: Context, pkg: String, cls: String) {
        UnstartableServices.onServiceRan(context, pkg, cls)
        val prefs = prefs(context)
        if (endsWhenRun(prefs.getString(pkg, null), cls)) prefs.edit().remove(pkg).apply()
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
