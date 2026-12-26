package me.skln.servicekeeper

import android.content.Context
import org.json.JSONObject

/**
 * Events waiting for the app to import them into its history. Flutter loads all preferences in
 * one block at startup, so an unbounded queue ends in an OutOfMemoryError there (#11).
 */
object AuditQueue {
    private const val KEY = "flutter.pending_audit_events"
    private const val MAX_CHARS = 200_000

    // Every event starts with "ts", and quotes inside values are escaped, so this only matches
    // between two events.
    private const val BOUNDARY = "},{\"ts\":"

    @Synchronized
    fun append(
        context: Context, pkg: String, cls: String, lbl: String,
        evt: String, trg: String, notes: String?
    ) {
        try {
            val event = JSONObject().apply {
                put("ts", java.time.Instant.now().toString())
                put("pkg", pkg)
                put("cls", cls)
                put("lbl", lbl)
                put("evt", evt)
                put("trg", trg)
                if (notes != null) put("notes", notes)
            }
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val queue = appended(prefs.getString(KEY, null), event.toString())
            prefs.edit().putString(KEY, queue).apply()
            KeeperWidget.refresh(context)
        } catch (_: Exception) {}
    }

    /** The waiting events as stored, or null. */
    fun raw(context: Context): String? =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).getString(KEY, null)

    @Synchronized
    fun trimStored(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY, null) ?: return
        if (raw.length > MAX_CHARS) prefs.edit().putString(KEY, trimmed(raw)).apply()
    }

    internal fun appended(raw: String?, event: String): String {
        val hasEvents = raw != null && raw.startsWith("[{") && raw.endsWith("}]")
        return trimmed(if (hasEvents) "${raw!!.dropLast(1)},$event]" else "[$event]")
    }

    /** Drops the oldest events without parsing: an oversized queue may not fit in memory twice. */
    internal fun trimmed(raw: String, maxChars: Int = MAX_CHARS): String {
        if (raw.length <= maxChars) return raw
        val cut = raw.indexOf(BOUNDARY, raw.length - maxChars)
        return if (cut < 0) "[]" else "[" + raw.substring(cut + 2)
    }
}
