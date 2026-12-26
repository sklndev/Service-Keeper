package me.skln.servicekeeper

import android.content.Context
import android.content.res.Configuration
import android.graphics.Typeface
import android.os.Build
import org.json.JSONObject

/**
 * How the widget looks: its own settings, or the app's where they say "same as app". The colours of
 * the copied systems are those of theme.dart, so change both.
 */
internal data class WidgetLook(
    val style: String,
    val backdrop: String,
    val mode: String,
    val icons: Boolean,
    /** "auto", "dial" or "timeline". */
    val shape: String,
) {
    /** KitKat was dark, so it only is light when that is asked for. */
    fun dark(systemDark: Boolean) = when (mode) {
        "light" -> false
        "dark" -> true
        else -> style == "kitkat" || systemDark
    }

    /** Corner of the card, in dp. */
    val corner get() = when (style) {
        "oreo" -> 6f
        "kitkat" -> 3f
        "ios" -> 26f
        else -> 28f
    }

    /** A see-through card with a bright edge. A widget cannot blur what is behind it. */
    val glass get() = style == "ios" || style == "frosted"

    fun colors(context: Context, dark: Boolean): WatchColors {
        val bad = if (dark) 0xFFFFB4AB.toInt() else 0xFFBA1A1A.toInt()
        val onBad = if (dark) 0xFF690005.toInt() else 0xFFFFFFFF.toInt()
        fun of(page: Long, ink: Long, soft: Long, tick: Long, mark: Long) =
            WatchColors(page.toInt(), ink.toInt(), soft.toInt(), tick.toInt(), mark.toInt(), bad, onBad)
        return when (style) {
            "ios" -> if (dark) of(0xFF1C1C1E, 0xFFFFFFFF, 0xFFAEAEB2, 0xFF6C6C70, 0xFF0A84FF)
            else of(0xFFF2F2F7, 0xFF000000, 0xFF6C6C70, 0xFF8E8E93, 0xFF007AFF)
            "oreo" -> if (dark) of(0xFF303030, 0xFFFFFFFF, 0xFFC0C0C0, 0xFF7A7A7A, 0xFF80CBC4)
            else of(0xFFFAFAFA, 0xFF212121, 0xFF666666, 0xFF9E9E9E, 0xFF00897B)
            "kitkat" -> if (dark) of(0xFF000000, 0xFFFFFFFF, 0xFFBEBEBE, 0xFF666666, 0xFF33B5E5)
            else of(0xFFF3F3F3, 0xFF000000, 0xFF4C4C4C, 0xFF999999, 0xFF007FAB)
            else -> wallpaper(context, dark, ::of)
        }
    }

    /** The wallpaper's colours where Android has them, else the app's teal. */
    private fun wallpaper(context: Context, dark: Boolean, of: (Long, Long, Long, Long, Long) -> WatchColors): WatchColors {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return if (dark) of(0xFF17211E, 0xFFDEE4E0, 0xFFBEC9C4, 0xFF89938F, 0xFF86D6C3)
            else of(0xFFEAF3EF, 0xFF171D1B, 0xFF3F4945, 0xFF6F7975, 0xFF006B5C)
        }
        fun c(id: Int) = context.getColor(id).toLong()
        return if (dark) of(c(android.R.color.system_neutral1_900), c(android.R.color.system_neutral1_100),
            c(android.R.color.system_neutral2_200), c(android.R.color.system_neutral2_400),
            c(android.R.color.system_accent1_200))
        else of(c(android.R.color.system_neutral1_50), c(android.R.color.system_neutral1_900),
            c(android.R.color.system_neutral2_700), c(android.R.color.system_neutral2_500),
            c(android.R.color.system_accent1_600))
    }

    /** The style's own face, which comes with Flutter's files. */
    fun font(context: Context, strong: Boolean): Typeface = fonts.getOrPut("$style$strong") {
        val old = when (style) {
            "oreo" -> "RobotoOreo-${if (strong) "Medium" else "Regular"}"
            "kitkat" -> "RobotoKitKat-${if (strong) "Bold" else "Regular"}"
            else -> null
        }
        try {
            val builder = Typeface.Builder(context.assets, "flutter_assets/assets/fonts/${old ?: "Inter"}.ttf")
            if (old == null) {
                builder.setFontVariationSettings("'wght' ${if (strong) 640 else 440}, 'opsz' ${if (strong) 32 else 14}")
            }
            builder.build()
        } catch (_: Exception) { null } ?: if (strong) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
    }

    companion object {
        private val fonts = mutableMapOf<String, Typeface>()

        fun systemDark(context: Context) =
            context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK ==
                Configuration.UI_MODE_NIGHT_YES

        fun load(context: Context): WidgetLook {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val app = try { JSONObject(prefs.getString("flutter.look", null) ?: "{}") } catch (_: Exception) { JSONObject() }
            return resolve(
                { app.optString(it).ifEmpty { null } },
                prefs.getString("flutter.widget_style", null),
                prefs.getString("flutter.widget_backdrop", null),
                prefs.getBoolean("flutter.widget_icons", true),
                prefs.getString("flutter.widget_shape", null),
            )
        }

        /** [app] reads the app's look. [style] and [backdrop] are null for the app's own. */
        fun resolve(app: (String) -> String?, style: String?, backdrop: String?, icons: Boolean, shape: String?) =
            WidgetLook(
                style ?: app("style") ?: "expressive",
                backdrop ?: app("backdrop") ?: "gradient",
                app("themeMode") ?: "system",
                icons,
                shape ?: "auto",
            )
    }
}
