package me.skln.servicekeeper

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import androidx.core.app.NotificationCompat
import org.json.JSONArray

internal enum class AccessKind(val watchedKey: String, val seenKey: String, val title: Int) {
    ACCESSIBILITY("flutter.a11y_monitored", "a11y_seen", R.string.new_access_accessibility),
    LISTENER("flutter.notif_monitored", "notif_seen", R.string.new_access_notifications),
}

/**
 * Asks whether to watch an app that was just given accessibility or notification access.
 *
 * Asked then, and not when the app is installed: a watched access is put back when it is
 * missing, so a "yes" before the user has granted it would grant it for them.
 */
internal object NewAccess {
    const val WATCH = "me.skln.servicekeeper.WATCH_ACCESS"
    const val IGNORE = "me.skln.servicekeeper.IGNORE_ACCESS"
    private const val CHANNEL_ID = "new_access"
    private const val ASK_KEY = "flutter.ask_new_access"

    /** What to ask about, and what to remember. The first look only remembers. */
    fun compare(enabled: Set<String>, seen: Set<String>?, watched: Set<String>): Pair<Set<String>, Set<String>> {
        val all = seen.orEmpty() + enabled
        return (if (seen == null) emptySet() else enabled - seen - watched) to all
    }

    /** Call with every access Android gives right now. */
    @Synchronized
    fun check(context: Context, kind: AccessKind, enabled: Set<String>) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        // The app watches what it finds on its first start, so there is nothing to ask before.
        val watched = keysIn(prefs.getString(kind.watchedKey, null)) ?: return
        val seen = keysIn(prefs.getString(kind.seenKey, null))
        val (ask, remember) = compare(enabled, seen, watched)
        // An app that is installed again is new again.
        val kept = remember.filter { context.isInstalled(it.substringBefore('/')) }.toSet()
        if (kept != seen) prefs.edit().putString(kind.seenKey, JSONArray(kept.toList()).toString()).apply()
        if (!prefs.getBoolean(ASK_KEY, true)) return
        ask.groupBy { it.substringBefore('/') }
            .filterKeys { it != context.packageName && !isSystemApp(context, it) }
            .forEach { (pkg, keys) -> notify(context, kind, pkg, keys) }
    }

    /** Takes back questions the user has answered in the app. */
    fun onWatchedChanged(context: Context, prefKey: String?) {
        val kind = AccessKind.entries.find { it.watchedKey == prefKey } ?: return
        val watched = keysIn(
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).getString(prefKey, null)
        ).orEmpty()
        val nm = context.getSystemService(NotificationManager::class.java)
        for (pkg in watched.map { it.substringBefore('/') }.distinct()) nm.cancel(tag(kind, pkg), 1)
    }

    fun answer(context: Context, intent: Intent) {
        val kind = AccessKind.entries.find { it.name == intent.getStringExtra("kind") } ?: return
        val pkg = intent.getStringExtra("package") ?: return
        if (intent.action == WATCH) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val watched = keysIn(prefs.getString(kind.watchedKey, null)).orEmpty() +
                intent.getStringArrayExtra("keys").orEmpty()
            prefs.edit().putString(kind.watchedKey, JSONArray(watched.toList()).toString()).apply()
        }
        context.getSystemService(NotificationManager::class.java).cancel(tag(kind, pkg), 1)
    }

    private fun notify(context: Context, kind: AccessKind, pkg: String, keys: List<String>) {
        val nm = context.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(
            CHANNEL_ID, context.appString(R.string.new_access_channel), NotificationManager.IMPORTANCE_HIGH
        ))
        val text = context.appString(R.string.new_access_text)
        fun button(action: String): PendingIntent = PendingIntent.getBroadcast(
            context, (action + tag(kind, pkg)).hashCode(),
            Intent(context, NewAccessReceiver::class.java).setAction(action)
                .putExtra("kind", kind.name).putExtra("package", pkg)
                .putExtra("keys", keys.toTypedArray()),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        nm.notify(tag(kind, pkg), 1, NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_keeper)
            .setContentTitle(context.appString(kind.title, context.getAppName(pkg)))
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(PendingIntent.getActivity(
                context, 0, Intent(context, MainActivity::class.java),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            ))
            .addAction(0, context.appString(R.string.new_access_watch), button(WATCH))
            .addAction(0, context.appString(R.string.new_access_ignore), button(IGNORE))
            .build())
    }

    private fun tag(kind: AccessKind, pkg: String) = "${kind.name}/$pkg"

    private fun isSystemApp(context: Context, pkg: String): Boolean = try {
        context.packageManager.getApplicationInfo(pkg, 0).flags and ApplicationInfo.FLAG_SYSTEM != 0
    } catch (_: Exception) { true }

    private fun keysIn(json: String?): Set<String>? {
        val list = try { JSONArray(json ?: return null) } catch (_: Exception) { return null }
        return (0 until list.length()).map(list::getString).toSet()
    }
}

class NewAccessReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = NewAccess.answer(context, intent)
}
