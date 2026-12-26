package me.skln.servicekeeper

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Icon
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import android.widget.RemoteViewsService

/** One app's restarts in one quarter hour. */
internal class WidgetRow(val time: String, val pkg: String, val app: String, val times: Int, val failed: Boolean)

/** The list in a larger widget, which the home screen can scroll. */
class WidgetList : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory = Rows(applicationContext)

    private class Rows(private val context: Context) : RemoteViewsFactory {
        private var rows = emptyList<WidgetRow>()
        private var look = WidgetLook.load(context)
        private val icons = mutableMapOf<String, Icon?>()
        private lateinit var light: WatchColors
        private lateinit var night: WatchColors

        override fun onCreate() {}

        override fun onDataSetChanged() {
            look = WidgetLook.load(context)
            light = look.colors(context, look.dark(false))
            night = look.colors(context, look.dark(true))
            rows = KeeperWidget.rows(context)
        }

        override fun onDestroy() {}
        override fun getCount() = rows.size
        override fun getViewTypeCount() = 1
        override fun getItemId(position: Int) = position.toLong()
        override fun hasStableIds() = false
        override fun getLoadingView(): RemoteViews? = null

        override fun getViewAt(position: Int): RemoteViews? {
            val row = rows.getOrNull(position) ?: return null
            return RemoteViews(context.packageName, R.layout.widget_row).apply {
                fun colour(id: Int, pick: (WatchColors) -> Int) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        setColorInt(id, "setTextColor", pick(light), pick(night))
                    } else {
                        setTextColor(id, pick(if (look.dark(WidgetLook.systemDark(context))) night else light))
                    }
                }
                setTextViewText(R.id.time, row.time)
                setTextViewText(R.id.app, row.app)
                setTextViewText(R.id.times, if (row.times > 1) "×${row.times}" else "")
                colour(R.id.time) { it.soft }
                colour(R.id.app) { if (row.failed) it.bad else it.ink }
                colour(R.id.times) { it.soft }
                // Named by resource, not sent as a picture: a launcher gave rows each other's pictures.
                val icon = if (look.icons) icon(row.pkg) else null
                setViewVisibility(R.id.icon, if (icon == null) View.GONE else View.VISIBLE)
                if (icon != null) setImageViewIcon(R.id.icon, icon)
                setOnClickFillInIntent(R.id.row, Intent())
            }
        }

        private fun icon(pkg: String): Icon? = icons.getOrPut(pkg) {
            try {
                val id = context.packageManager.getApplicationInfo(pkg, 0).icon
                if (id == 0) null else Icon.createWithResource(pkg, id)
            } catch (_: Exception) {
                null
            }
        }
    }
}

/** The app's icon [size] pixels square, or null if it has gone. */
internal fun Context.appIcon(pkg: String, size: Int): Bitmap? = try {
    val drawable = packageManager.getApplicationIcon(pkg)
    Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888).also {
        drawable.setBounds(0, 0, size, size)
        drawable.draw(Canvas(it))
    }
} catch (_: Exception) {
    null
}
