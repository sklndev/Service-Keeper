package me.skln.servicekeeper

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.util.SizeF
import android.widget.RemoteViews
import org.json.JSONArray
import java.time.Duration
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import kotlin.math.min

/** The dial on the home screen, with a button when something is stopped. */
class KeeperWidget : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = refresh(context)

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) =
        refresh(context)

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == PICK) {
            pick(intent.getIntExtra(PART, -1), intent.getBooleanExtra(DIAL, true))
            // Only the view of the day changed, so what was last read will do.
            redraw(context)
        }
        if (intent.action != RESTART) return
        restartingUntil = System.currentTimeMillis() + RESTART_SHOWN_MS
        refresh(context)
        val app = context.applicationContext
        val pending = goAsync()
        Thread {
            try {
                restartStopped(app)
            } finally {
                restartingUntil = 0
                refresh(app)
                pending.finish()
            }
        }.start()
    }

    companion object {
        private const val TAG = "KeeperWidget"
        private const val RESTART = "me.skln.servicekeeper.WIDGET_RESTART"
        private const val PICK = "me.skln.servicekeeper.WIDGET_PICK"
        private const val PART = "part"
        private const val DIAL = "dial"

        /** The tapped part, and whether it was on the dial. Forgotten with the process. */
        private var picked: Pair<Int, Boolean>? = null

        /** What was last read, and whether something has happened since. */
        private var read: WatchDay? = null
        @Volatile private var stale = true
        private const val KEPT_MINUTES = 5L

        /** A second tap on the same part shows the whole day again. */
        private fun pick(part: Int, dial: Boolean) {
            picked = (part to dial).takeIf { part in 0 until WidgetWindow.PARTS && it != picked }
        }

        private fun window(now: LocalDateTime) = picked?.let { (part, dial) ->
            if (dial) WidgetWindow.onDial(part, now) else WidgetWindow.onLine(part, now)
        }

        private fun events(day: WatchDay): List<List<WatchDay.Event>> {
            val (from, to) = window(day.now) ?: return day.slots
            return day.slots.map { slot -> slot.filter { !it.at.isBefore(from) && it.at.isBefore(to) } }
        }

        /** Newest first, one line for an app's restarts in the same quarter hour. */
        internal fun rows(context: Context): List<WidgetRow> {
            val names = mutableMapOf<String, String>()
            return events(WatchDay.history(context)).asReversed().asSequence().flatMap { slot ->
                slot.groupBy { it.pkg }.map { (pkg, all) ->
                    WidgetRow(all.maxOf { it.at }.format(CLOCK), pkg, names.getOrPut(pkg) { context.getAppName(pkg) },
                        all.size, all.any { it.type == "RESTART_FAILED" })
                }
            }.take(40).toList()
        }

        private val CLOCK: DateTimeFormatter = DateTimeFormatter.ofPattern("HH:mm")
        private const val RESTART_SHOWN_MS = 20_000L
        private val handler = Handler(Looper.getMainLooper())
        private var restartingUntil = 0L
        private var waiting: Runnable? = null

        private fun ids(context: Context): IntArray =
            AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context, KeeperWidget::class.java))

        /** Starts what is stopped, as a restart by hand does in the app. */
        private fun restartStopped(context: Context) {
            val stopped = WatchDay.load(context).stoppedKeys
            val raw = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).getString(SERVICES_KEY, "[]")
            val list = try { JSONArray(raw) } catch (_: Exception) { return }
            for (i in 0 until list.length()) {
                val it = list.getJSONObject(i)
                val pkg = it.getString("packageName")
                val cls = it.getString("serviceClass")
                if ("$pkg/$cls" !in stopped) continue
                RelaunchHolds.clear(context, pkg)
                val label = it.getString("displayLabel")
                val entry = PendingRelaunchQueue.Entry(pkg, cls, label, it.optBoolean("notificationsEnabled", true))
                val start = ShizukuExecutor.startServiceDetailed(
                    context, entry, it.optBoolean("appRestartEnabled", false), byHand = true)
                AuditQueue.append(context, pkg, cls, label,
                    if (start.ok) "RESTART_SUCCESS" else "RESTART_FAILED", "MANUAL", start.detail)
            }
        }

        /** Draws it afresh, once for changes that come close together. */
        fun refresh(context: Context) {
            stale = true
            redraw(context)
        }

        private fun redraw(context: Context) {
            val app = context.applicationContext
            handler.post {
                waiting?.let(handler::removeCallbacks)
                waiting = Runnable {
                    if (ids(app).isNotEmpty()) Thread {
                        try { drawAll(app) } catch (e: Exception) { Log.w(TAG, "widget not drawn", e) }
                    }.start()
                }.also { handler.postDelayed(it, 700) }
            }
        }

        /** For a problem report: the phone, each widget's size and settings, and what drawing it logged. */
        fun report(context: Context): String {
            val manager = AppWidgetManager.getInstance(context)
            val home = context.packageManager.resolveActivity(
                Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), 0)?.activityInfo?.packageName
            val version = context.packageManager.getPackageInfo(context.packageName, 0).versionName
            val density = context.resources.displayMetrics.density
            val log = try {
                // An app may always read its own lines.
                Runtime.getRuntime().exec(arrayOf("logcat", "-d", "-t", "200", "-s", TAG)).inputStream
                    .bufferedReader().use { it.readText() }
            } catch (_: Exception) {
                ""
            }
            return buildString {
                appendLine("Service Keeper $version")
                appendLine("${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE}")
                appendLine("Launcher: $home, density $density")
                appendLine("Look: ${WidgetLook.load(context)}")
                @Suppress("DEPRECATION")
                for (id in ids(context)) {
                    val options = manager.getAppWidgetOptions(id)
                    appendLine("Widget $id: ${options.keySet().sorted().joinToString { "$it=${options.get(it)}" }}")
                }
                appendLine().append(log)
            }
        }

        /** Asks the launcher to place it. False if it can't. */
        fun pin(context: Context): Boolean {
            val manager = AppWidgetManager.getInstance(context)
            return manager.isRequestPinAppWidgetSupported &&
                manager.requestPinAppWidget(ComponentName(context, KeeperWidget::class.java), null, null)
        }

        @Synchronized
        private fun drawAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val kept = read?.takeIf { !stale && it.now.isAfter(LocalDateTime.now().minusMinutes(KEPT_MINUTES)) }
            stale = false
            val day = kept ?: WatchDay.load(context).also { read = it }
            val look = WidgetLook.load(context)
            val words = words(context, day)
            for (id in ids(context)) {
                manager.updateAppWidget(id, views(context, id, day, words, look, manager.getAppWidgetOptions(id)))
            }
            manager.notifyAppWidgetViewDataChanged(ids(context), R.id.list)
        }

        private fun views(
            context: Context, id: Int, day: WatchDay, words: WatchWords, look: WidgetLook, options: Bundle,
        ): RemoteViews {
            val dp = context.resources.displayMetrics.density
            // The size while the phone is upright. Turned sideways the launcher scales it. Android 12
            // lists the sizes, which some launchers keep right when the two older numbers are stale.
            @Suppress("DEPRECATION")
            val upright = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                options.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES)?.maxByOrNull { it.height }
            } else {
                null
            }
            val older = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 150) to
                options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 150)
            Log.i(TAG, "widget $id is $upright, older options $older")
            val width = (upright?.width?.toInt() ?: older.first).coerceIn(110, 600)
            val height = (upright?.height?.toInt() ?: older.second).coerceIn(56, 400)
            val shape = when {
                look.shape == "timeline" -> if (height < 130) WatchFace.Shape.LINE else WatchFace.Shape.STACK
                width < height * 1.6 -> WatchFace.Shape.ROUND
                height < 130 -> if (look.shape == "dial") WatchFace.Shape.ROUND else WatchFace.Shape.LINE
                else -> WatchFace.Shape.BOTH
            }
            // A round one is square whatever the space, or the zones would not match the picture.
            val w = if (shape == WatchFace.Shape.ROUND) min(width, height) else width
            val h = if (shape == WatchFace.Shape.ROUND) w else height
            val sharp = min(dp, 1000f / maxOf(w, h)) // Android limits how large a widget's pictures are.

            val mark = window(day.now)?.let { (from, to) -> day.age(from).coerceAtLeast(0f)..day.age(to).coerceAtMost(1f) }
                ?.takeIf { it.start < it.endInclusive }
            fun picture(dark: Boolean) =
                WatchFace(day, words, look.colors(context, dark), look.font(context, true), look.font(context, false),
                    sharp, look, mark).draw((w * sharp).toInt(), (h * sharp).toInt(), shape)

            val layout = when (shape) {
                WatchFace.Shape.ROUND -> R.layout.widget_face
                WatchFace.Shape.LINE -> R.layout.widget_line
                WatchFace.Shape.BOTH -> R.layout.widget_both
                WatchFace.Shape.STACK -> R.layout.widget_stack
            }
            val dial = shape == WatchFace.Shape.ROUND || shape == WatchFace.Shape.BOTH
            val systemDark = WidgetLook.systemDark(context)
            return RemoteViews(context.packageName, layout).apply {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && look.dark(false) != look.dark(true)) {
                    setIcon(R.id.face, "setImageIcon", Icon.createWithBitmap(picture(look.dark(false))),
                        Icon.createWithBitmap(picture(look.dark(true))))
                } else {
                    setImageViewBitmap(R.id.face, picture(look.dark(systemDark)))
                }
                val open = PendingIntent.getActivity(
                    context, 0, Intent(context, MainActivity::class.java),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                )
                val said = (listOf(words.title) + words.notes).joinToString(", ")
                setOnClickPendingIntent(R.id.open, open)
                setContentDescription(R.id.open, said)
                for ((part, zone) in ZONES.withIndex()) {
                    // Each needs its own address, or they would share one intent.
                    val tap = Intent(context, KeeperWidget::class.java).setAction(PICK)
                        .setData(Uri.parse("keeper://widget/$dial/$part")).putExtra(PART, part).putExtra(DIAL, dial)
                    setOnClickPendingIntent(zone, PendingIntent.getBroadcast(
                        context, 2, tap, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
                    val (from, to) = if (dial) WidgetWindow.onDial(part, day.now) else WidgetWindow.onLine(part, day.now)
                    setContentDescription(zone, "${from.format(CLOCK)} – ${to.format(CLOCK)}")
                }
                if (words.action == null) {
                    // On the timeline there is no button, so the whole upper half opens the app.
                    setOnClickPendingIntent(R.id.act, open)
                    setContentDescription(R.id.act, said)
                } else {
                    setOnClickPendingIntent(R.id.act, PendingIntent.getBroadcast(
                        context, 1, Intent(context, KeeperWidget::class.java).setAction(RESTART),
                        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                    ))
                    setContentDescription(R.id.act, words.action)
                }
                if (shape == WatchFace.Shape.BOTH || shape == WatchFace.Shape.STACK) {
                    val list = Intent(context, WidgetList::class.java).setData(Uri.parse("keeper://list/$id"))
                    @Suppress("DEPRECATION")
                    setRemoteAdapter(R.id.list, list)
                    setEmptyView(R.id.list, R.id.none)
                    setTextViewText(R.id.none, context.appLanguageResources().getString(R.string.widget_no_restarts))
                    setTextColor(R.id.none, look.colors(context, look.dark(systemDark)).soft)
                    // The row adds nothing to it, but Android asks for one that could.
                    val mutable = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
                    setPendingIntentTemplate(R.id.list, PendingIntent.getActivity(
                        context, 3, Intent(context, MainActivity::class.java),
                        mutable or PendingIntent.FLAG_UPDATE_CURRENT))
                }
            }
        }

        private val ZONES = intArrayOf(R.id.z0, R.id.z1, R.id.z2, R.id.z3, R.id.z4, R.id.z5, R.id.z6, R.id.z7)

        private fun words(context: Context, day: WatchDay): WatchWords {
            val res = context.appLanguageResources()
            window(day.now)?.let { (from, to) ->
                val inside = events(day).flatten()
                val done = inside.count { it.type == "RESTART_SUCCESS" }
                return WatchWords(
                    "${from.format(CLOCK)}–${to.format(CLOCK)}",
                    listOf(if (inside.isEmpty()) res.getString(R.string.widget_no_restarts)
                        else res.getQuantityString(R.plurals.widget_restarts, done, done)),
                    null, inside.size > done)
            }
            val apps = day.stopped.distinct()
            val busy = System.currentTimeMillis() < restartingUntil
            return when {
                day.watched == 0 -> WatchWords(res.getString(R.string.widget_empty), emptyList(), null, false)
                !day.ready -> WatchWords(res.getString(R.string.widget_not_watching),
                    listOf(res.getString(R.string.shizuku_offline)), null, true)
                apps.isNotEmpty() -> WatchWords(
                    res.getString(R.string.widget_stopped, day.stopped.size),
                    listOf(if (busy) res.getString(R.string.widget_restarting) else listOfNotNull(
                        if (apps.size == 1) context.getAppName(apps[0])
                        else res.getQuantityString(R.plurals.widget_apps, apps.size, apps.size),
                        day.downSince?.let { short(context, Duration.between(it, day.now)) },
                    ).joinToString(" · ")),
                    if (busy) null else res.getString(R.string.widget_restart), true)
                else -> WatchWords(res.getString(R.string.widget_all_running), listOfNotNull(
                    if (day.done == 0) res.getString(R.string.widget_no_restarts)
                    else res.getQuantityString(R.plurals.widget_restarts, day.done, day.done),
                    if (day.down.toMinutes() > 0) res.getString(R.string.widget_down, short(context, day.down)) else null,
                ), null, false)
            }
        }

        private fun short(context: Context, d: Duration): String = when {
            d.toHours() > 0 -> context.appString(R.string.duration_hours_minutes, d.toHours(), d.toMinutes() % 60)
            else -> context.appString(R.string.duration_minutes, maxOf(d.toMinutes(), 1))
        }
    }
}
