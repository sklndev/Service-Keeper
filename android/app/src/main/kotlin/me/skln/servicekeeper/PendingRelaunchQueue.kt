package me.skln.servicekeeper

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * Services that can only be recovered by relaunching their app. KeeperForegroundService
 * relaunches those apps together, after one countdown, once the device is idle (per the
 * current relaunch-idle mode), or right after the unlock for the "locked" mode.
 */
object PendingRelaunchQueue {
    private const val QUEUE_KEY = "flutter.pending_locked_relaunches"

    /** Everything waiting, except what [RelaunchHolds] holds back. Forgets uninstalled apps. */
    @Synchronized
    fun waiting(context: Context): List<Entry> {
        val (installed, gone) = readAll(context).partition { context.isInstalled(it.packageName) }
        if (gone.isNotEmpty()) writeAll(context, installed)
        return installed.filterNot { RelaunchHolds.isHeld(context, it.packageName, it.serviceClass) }
    }

    @Synchronized
    fun remove(context: Context, entries: Collection<Entry>) =
        writeAll(context, readAll(context) - entries.toSet())

    data class Entry(
        val packageName: String,
        val serviceClass: String,
        val label: String,
        val notifEnabled: Boolean
    )

    @Synchronized
    fun enqueue(context: Context, entry: Entry) {
        // Avoid piling up duplicate entries for the same service.
        val others = readAll(context).filterNot {
            it.packageName == entry.packageName && it.serviceClass == entry.serviceClass
        }
        writeAll(context, others + entry)
    }

    private fun writeAll(context: Context, entries: List<Entry>) {
        val arr = JSONArray()
        for (entry in entries) {
            arr.put(JSONObject().apply {
                put("packageName", entry.packageName)
                put("serviceClass", entry.serviceClass)
                put("label", entry.label)
                put("notifEnabled", entry.notifEnabled)
            })
        }
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit().putString(QUEUE_KEY, arr.toString()).apply()
    }

    private fun readAll(context: Context): List<Entry> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(QUEUE_KEY, null) ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).map { i ->
                val obj = arr.getJSONObject(i)
                Entry(
                    packageName = obj.getString("packageName"),
                    serviceClass = obj.getString("serviceClass"),
                    label = obj.optString("label", obj.getString("packageName")),
                    notifEnabled = obj.optBoolean("notifEnabled", true)
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
    }
}
