package me.skln.servicekeeper

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import org.json.JSONArray
import java.time.Duration
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId

/**
 * The last day as the dial shows it, read without Flutter for the home screen widget. The rules are
 * those of outage.dart, watch_summary.dart and watch_header.dart.
 */
internal class WatchDay(
    val now: LocalDateTime,
    val ready: Boolean,
    val watched: Int,
    /** Package names of apps with something stopped, once per stopped service. */
    val stopped: List<String>,
    private val events: List<Event>,
    val outages: List<Outage>,
    /** The stopped services as "pkg/cls". */
    val stoppedKeys: Set<String> = emptySet(),
) {
    class Event(val at: LocalDateTime, val pkg: String, val cls: String, val type: String)

    class Outage(val pkg: String, val from: LocalDateTime, val to: LocalDateTime, val open: Boolean) {
        val length: Duration get() = Duration.between(from, to)
    }

    private val start: LocalDateTime =
        now.withMinute(now.minute / 15 * 15).withSecond(0).withNano(0).minusMinutes(23 * 60 + 45)

    /** Where a moment sits, from 0, a day ago, to 1, the end of this quarter hour. */
    fun age(at: LocalDateTime): Float =
        (Duration.between(start, at).toMillis() / (24 * 3_600_000f)).coerceIn(0f, 1f)

    /** How each try ended. The try itself is not counted, as in the app. */
    val restarts: List<Event> = events.filter {
        (it.type == "RESTART_SUCCESS" || it.type == "RESTART_FAILED") && !it.at.isBefore(start)
    }
    val done get() = restarts.count { it.type == "RESTART_SUCCESS" }

    /** Restarts of each of the day's 96 quarter hours, oldest first. */
    val slots: List<List<Event>> = List(SLOTS) { mutableListOf<Event>() }.also { slots ->
        for (e in restarts) {
            val slot = (Duration.between(start, e.at).toMinutes() / 15).toInt()
            if (slot in 0 until SLOTS) slots[slot].add(e)
        }
    }

    /** How long anything was down, counting what was down together once. */
    val down: Duration = run {
        var total = Duration.ZERO
        var until = start
        for (o in outages) {
            val from = maxOf(o.from, until)
            if (o.to.isAfter(from)) total = total.plus(Duration.between(from, o.to))
            until = maxOf(until, o.to)
        }
        total
    }

    val downSince: LocalDateTime? = outages.filter { it.open }.minOfOrNull { it.from }

    companion object {
        const val SLOTS = 96
        private val TYPES = listOf("RESTART_SUCCESS", "RESTART_FAILED", "DETECTED_STOPPED", "DISABLED", "REMOVED")
        private val PATIENCE = Duration.ofHours(1)

        /** Asks Shizuku what runs, so not on the main thread. */
        fun load(context: Context): WatchDay {
            val now = LocalDateTime.now()
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val list = try { JSONArray(prefs.getString(SERVICES_KEY, "[]")) } catch (_: Exception) { JSONArray() }
            val services = (0 until list.length()).map(list::getJSONObject)
                .filter { it.optBoolean("enabled", true) }
                .filterNot {
                    UnstartableServices.contains(context, it.getString("packageName"), it.getString("serviceClass"),
                        it.optBoolean("appRestartEnabled", false))
                }
                .map { it.getString("packageName") to it.getString("serviceClass") }
            val ready = ShizukuExecutor.isReady()
            val stopped = if (!ready) emptyList() else services.groupBy({ it.first }, { it.second })
                .flatMap { (pkg, classes) ->
                    val running = ShizukuExecutor.runningServices(pkg) ?: return@flatMap emptyList()
                    classes.filter { (pkg to it) !in running }.map { pkg to it }
                }
            val events = events(context, now)
            val keys = stopped.map { "${it.first}/${it.second}" }.toSet()
            return WatchDay(now, ready, services.size, stopped.map { it.first }, events,
                outages(events, now, keys), keys)
        }

        /** The last day without asking what runs, for the widget's list. */
        fun history(context: Context): WatchDay {
            val now = LocalDateTime.now()
            return WatchDay(now, true, 0, emptyList(), events(context, now), emptyList())
        }

        private fun events(context: Context, now: LocalDateTime) =
            (stored(context, now.minusHours(24)) + queued(AuditQueue.raw(context)))
                .filter { it.type in TYPES && it.at.isAfter(now.minusHours(24)) }

        private fun stored(context: Context, from: LocalDateTime): List<Event> = try {
            // The app writes local time as text, which sorts as it should.
            SQLiteDatabase.openDatabase(
                context.getDatabasePath("service_keeper.db").path, null, SQLiteDatabase.OPEN_READONLY
            ).use { db ->
                db.rawQuery(
                    "SELECT timestamp, package_name, service_class, event_type FROM audit_log WHERE timestamp >= ?",
                    arrayOf(from.toString())
                ).use { c ->
                    buildList {
                        while (c.moveToNext()) {
                            // One row it can't read must not cost the rest of the day.
                            val at = try { LocalDateTime.parse(c.getString(0)) } catch (_: Exception) { continue }
                            add(Event(at, c.getString(1), c.getString(2), c.getString(3)))
                        }
                    }
                }
            }
        } catch (_: Exception) { emptyList() } // Not opened yet, so there is no history.

        private fun queued(raw: String?): List<Event> = try {
            val list = JSONArray(raw ?: "[]")
            (0 until list.length()).map(list::getJSONObject).map {
                Event(LocalDateTime.ofInstant(Instant.parse(it.getString("ts")), ZoneId.systemDefault()),
                    it.getString("pkg"), it.getString("cls"), it.getString("evt"))
            }
        } catch (_: Exception) { emptyList() }

        /** As outagesIn() in outage.dart, without those under a minute. */
        fun outages(events: List<Event>, now: LocalDateTime, stopped: Set<String>): List<Outage> {
            val found = mutableListOf<Outage>()
            for ((key, own) in events.sortedBy { it.at }.groupBy { "${it.pkg}/${it.cls}" }) {
                var from: LocalDateTime? = null
                var seen = now
                fun end(to: LocalDateTime, open: Boolean = false) {
                    found.add(Outage(own[0].pkg, from!!, to, open))
                    from = null
                }
                for (e in own) {
                    if (from != null && Duration.between(seen, e.at) > PATIENCE) end(seen)
                    when (e.type) {
                        "DETECTED_STOPPED" -> { if (from == null) from = e.at; seen = e.at }
                        "RESTART_FAILED" -> seen = e.at
                        else -> if (from != null) end(e.at)
                    }
                }
                if (from != null) { if (key in stopped) end(now, open = true) else end(seen) }
            }
            return found.filter { it.length.seconds >= 60 }.sortedBy { it.from }
        }
    }
}
