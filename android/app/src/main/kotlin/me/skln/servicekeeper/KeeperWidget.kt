package me.skln.servicekeeper

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Typeface
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.widget.RemoteViews
import java.time.Duration
import java.time.format.DateTimeFormatter
import kotlin.math.min

/** The dial on the home screen, with a button when something is stopped. */
class KeeperWidget : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = refresh(context)

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) =
        refresh(context)

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action != RESTART) return
        restartingUntil = System.currentTimeMillis() + RESTART_SHOWN_MS
        MonitorWorker.runNowForAll(context)
        refresh(context)
        // If nothing came of it, the button has to come back.
        handler.postDelayed({ refresh(context.applicationContext) }, RESTART_SHOWN_MS + 500)
    }

    companion object {
        private const val RESTART = "me.skln.servicekeeper.WIDGET_RESTART"
        private const val RESTART_SHOWN_MS = 20_000L
        private val handler = Handler(Looper.getMainLooper())
        private var restartingUntil = 0L
        private var waiting: Runnable? = null

        private fun ids(context: Context): IntArray =
            AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context, KeeperWidget::class.java))

        /** Draws it afresh, once for changes that come close together. */
        fun refresh(context: Context) {
            val app = context.applicationContext
            handler.post {
                waiting?.let(handler::removeCallbacks)
                waiting = Runnable {
                    if (ids(app).isNotEmpty()) Thread { try { drawAll(app) } catch (_: Exception) {} }.start()
                }.also { handler.postDelayed(it, 700) }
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
            val day = WatchDay.load(context)
            val words = words(context, day)
            for (id in ids(context)) manager.updateAppWidget(id, views(context, day, words, manager.getAppWidgetOptions(id)))
        }

        private fun views(context: Context, day: WatchDay, words: WatchWords, options: Bundle): RemoteViews {
            val dp = context.resources.displayMetrics.density
            // The size while the phone is upright. Turned sideways the launcher scales it.
            val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 150).coerceIn(110, 600)
            val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 150).coerceIn(56, 400)
            val shape = when {
                width < height * 1.6 -> WatchFace.Shape.ROUND
                height < 130 -> WatchFace.Shape.LINE
                else -> WatchFace.Shape.BOTH
            }
            // A round one is square whatever the space, or the zones would not match the picture.
            val w = if (shape == WatchFace.Shape.ROUND) min(width, height) else width
            val h = if (shape == WatchFace.Shape.ROUND) w else height
            val sharp = min(dp, 1000f / maxOf(w, h)) // Android limits how large a widget's pictures are.

            val font = { weight: Int -> inter(context, weight) }
            fun picture(dark: Boolean) =
                WatchFace(day, words, colors(context, dark), font(640), font(440), sharp)
                    .draw((w * sharp).toInt(), (h * sharp).toInt(), shape)

            val layout = when (shape) {
                WatchFace.Shape.ROUND -> R.layout.widget_face
                WatchFace.Shape.LINE -> R.layout.widget_line
                WatchFace.Shape.BOTH -> R.layout.widget_both
            }
            return RemoteViews(context.packageName, layout).apply {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    setIcon(R.id.face, "setImageIcon",
                        Icon.createWithBitmap(picture(dark = false)), Icon.createWithBitmap(picture(dark = true)))
                } else {
                    val night = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
                    setImageViewBitmap(R.id.face, picture(night == Configuration.UI_MODE_NIGHT_YES))
                }
                val open = PendingIntent.getActivity(
                    context, 0, Intent(context, MainActivity::class.java),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                )
                val said = (listOf(words.title) + words.notes).joinToString(", ")
                setOnClickPendingIntent(R.id.open, open)
                setContentDescription(R.id.open, said)
                if (shape == WatchFace.Shape.BOTH) {
                    setOnClickPendingIntent(R.id.log, open)
                    setContentDescription(R.id.log, words.log.joinToString(", ") { (time, app, times) -> "$time $app $times" })
                }
                if (words.action == null) {
                    setOnClickPendingIntent(R.id.act, open)
                    setContentDescription(R.id.act, words.action ?: said)
                } else {
                    setOnClickPendingIntent(R.id.act, PendingIntent.getBroadcast(
                        context, 1, Intent(context, KeeperWidget::class.java).setAction(RESTART),
                        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                    ))
                    setContentDescription(R.id.act, words.action)
                }
            }
        }

        private fun words(context: Context, day: WatchDay): WatchWords {
            val res = context.appLanguageResources()
            val log = day.slots.asReversed().asSequence().flatMap { slot ->
                slot.groupBy { it.pkg }.map { (pkg, all) ->
                    Triple(all.maxOf { it.at }.format(DateTimeFormatter.ofPattern("HH:mm")), context.getAppName(pkg),
                        if (all.size > 1) "×${all.size}" else "")
                }
            }.take(8).toList()
            val apps = day.stopped.distinct()
            val busy = System.currentTimeMillis() < restartingUntil
            return when {
                day.watched == 0 -> WatchWords(res.getString(R.string.widget_empty), emptyList(), null, false)
                !day.ready -> WatchWords(res.getString(R.string.widget_not_watching),
                    listOf(res.getString(R.string.shizuku_offline)), null, true, log)
                apps.isNotEmpty() -> WatchWords(
                    res.getString(R.string.widget_stopped, day.stopped.size),
                    listOf(if (busy) res.getString(R.string.widget_restarting) else listOfNotNull(
                        if (apps.size == 1) context.getAppName(apps[0])
                        else res.getQuantityString(R.plurals.widget_apps, apps.size, apps.size),
                        day.downSince?.let { short(context, Duration.between(it, day.now)) },
                    ).joinToString(" · ")),
                    if (busy) null else res.getString(R.string.widget_restart), true, log)
                else -> WatchWords(res.getString(R.string.widget_all_running), listOfNotNull(
                    if (day.done == 0) res.getString(R.string.widget_no_restarts)
                    else res.getQuantityString(R.plurals.widget_restarts, day.done, day.done),
                    if (day.down.toMinutes() > 0) res.getString(R.string.widget_down, short(context, day.down)) else null,
                ), null, false, log)
            }
        }

        private fun short(context: Context, d: Duration): String = when {
            d.toHours() > 0 -> context.appString(R.string.duration_hours_minutes, d.toHours(), d.toMinutes() % 60)
            else -> context.appString(R.string.duration_minutes, maxOf(d.toMinutes(), 1))
        }

        private val fonts = mutableMapOf<Int, Typeface>()

        /** The app's own font, which comes with Flutter's files. */
        private fun inter(context: Context, weight: Int): Typeface = fonts.getOrPut(weight) {
            try {
                Typeface.Builder(context.assets, "flutter_assets/assets/fonts/Inter.ttf")
                    .setFontVariationSettings("'wght' $weight, 'opsz' ${if (weight > 600) 32 else 14}").build()
            } catch (_: Exception) { null } ?: if (weight > 600) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
        }

        /** The wallpaper's colours where Android has them, else the app's teal. */
        private fun colors(context: Context, dark: Boolean): WatchColors {
            val bad = if (dark) 0xFFFFB4AB.toInt() else 0xFFBA1A1A.toInt()
            val onBad = if (dark) 0xFF690005.toInt() else 0xFFFFFFFF.toInt()
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
                return if (dark) WatchColors(0xFF17211E.toInt(), 0xFFDEE4E0.toInt(), 0xFFBEC9C4.toInt(),
                    0xFF89938F.toInt(), 0xFF86D6C3.toInt(), bad, onBad)
                else WatchColors(0xFFEAF3EF.toInt(), 0xFF171D1B.toInt(), 0xFF3F4945.toInt(),
                    0xFF6F7975.toInt(), 0xFF006B5C.toInt(), bad, onBad)
            }
            fun c(id: Int) = context.getColor(id)
            return if (dark) WatchColors(c(android.R.color.system_neutral1_900), c(android.R.color.system_neutral1_100),
                c(android.R.color.system_neutral2_200), c(android.R.color.system_neutral2_400),
                c(android.R.color.system_accent1_200), bad, onBad)
            else WatchColors(c(android.R.color.system_neutral1_50), c(android.R.color.system_neutral1_900),
                c(android.R.color.system_neutral2_700), c(android.R.color.system_neutral2_500),
                c(android.R.color.system_accent1_600), bad, onBad)
        }
    }
}
