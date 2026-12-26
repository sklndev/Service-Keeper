package me.skln.servicekeeper

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Shader
import android.graphics.RadialGradient
import android.graphics.Path
import android.graphics.LinearGradient
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/** What the widget says, already in the user's language. */
internal class WatchWords(
    val title: String,
    val notes: List<String>,
    /** On the button, or null for none. */
    val action: String?,
    val bad: Boolean,
)

internal class WatchColors(
    val page: Int, val ink: Int, val soft: Int, val tick: Int, val mark: Int, val bad: Int, val onBad: Int
)

/**
 * The dial of watch_dial.dart for the home screen: round when there is room for that, the timeline
 * when it is low and wide. A larger one has the day's list beside the dial or under the timeline,
 * which the widget puts over the room left free here.
 */
internal class WatchFace(
    private val day: WatchDay,
    private val words: WatchWords,
    private val colors: WatchColors,
    private val strong: Typeface,
    private val plain: Typeface,
    private val dp: Float,
    private val look: WidgetLook,
    /** The tapped window, as ages from 0 to 1. */
    private val picked: ClosedFloatingPointRange<Float>? = null,
) {
    enum class Shape { ROUND, LINE, BOTH, STACK }

    private companion object {
        /** Of the width, beside the list. widget_both.xml has the same. */
        const val DIAL_SHARE = 0.46f

        /** Of the height, above the list. widget_stack.xml has the same. */
        const val LINE_SHARE = 0.42f
    }

    private val pen = Paint(Paint.ANTI_ALIAS_FLAG).apply { strokeCap = Paint.Cap.ROUND }
    private val type = Paint(Paint.ANTI_ALIAS_FLAG).apply { fontFeatureSettings = "tnum" }

    fun draw(width: Int, height: Int, shape: Shape): Bitmap =
        Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).also { bitmap ->
            val canvas = Canvas(bitmap)
            val w = width.toFloat()
            val h = height.toFloat()
            val corner = min(look.corner * dp, h / 2)
            when (shape) {
                Shape.ROUND -> {
                    val size = min(w, h)
                    val box = RectF((w - size) / 2, (h - size) / 2, (w + size) / 2, (h + size) / 2)
                    background(canvas, box, size / 2)
                    round(canvas, w / 2, h / 2, size / 2 - 7 * dp)
                }
                Shape.LINE -> {
                    background(canvas, RectF(0f, 0f, w, h), corner)
                    line(canvas, w, h)
                }
                Shape.BOTH -> {
                    background(canvas, RectF(0f, 0f, w, h), corner)
                    // The names beside it need the wider half.
                    val size = min(h, w * DIAL_SHARE)
                    round(canvas, size / 2 + 2 * dp, h / 2, size / 2 - 8 * dp)
                }
                Shape.STACK -> {
                    background(canvas, RectF(0f, 0f, w, h), corner)
                    line(canvas, w, h * LINE_SHARE)
                }
            }
        }

    /** Plain, shaded or blotched like the app's mesh, which cannot move here. */
    private fun background(canvas: Canvas, box: RectF, corner: Float) {
        val path = Path().apply { addRoundRect(box, corner, corner, Path.Direction.CW) }
        val page = if (look.glass) colors.page and 0x00FFFFFF or (0xD9 shl 24) else colors.page
        canvas.drawPath(path, fill(page))
        canvas.save()
        canvas.clipPath(path)
        fun tint(alpha: Int, turn: Float): Int {
            val hsv = FloatArray(3).also { Color.colorToHSV(colors.mark, it) }
            hsv[0] = (hsv[0] + turn + 360) % 360
            return Color.HSVToColor(alpha, hsv)
        }
        fun wash(shader: Shader) {
            pen.style = Paint.Style.FILL
            pen.color = Color.BLACK
            pen.shader = shader
            canvas.drawRect(box, pen)
            pen.shader = null
        }
        when (look.backdrop) {
            "gradient" -> wash(LinearGradient(0f, box.top, 0f, box.bottom,
                tint(0x3A, 0f), tint(0, 0f), Shader.TileMode.CLAMP))
            "mesh", "moving" -> {
                val reach = max(box.width(), box.height()) * 0.7f
                for ((x, y, turn) in listOf(Triple(0f, 0f, 0f), Triple(1f, 0.25f, 55f), Triple(0.3f, 1f, -55f))) {
                    wash(RadialGradient(box.left + x * box.width(), box.top + y * box.height(), reach,
                        tint(0x55, turn), tint(0, turn), Shader.TileMode.CLAMP))
                }
            }
        }
        canvas.restore()
        if (look.glass) {
            val inner = RectF(box).apply { inset(0.75f * dp, 0.75f * dp) }
            canvas.drawRoundRect(inner, corner, corner, stroke(0x66FFFFFF, 1.5f * dp))
        }
    }

    private fun fill(color: Int) = pen.apply { this.color = color; style = Paint.Style.FILL }

    private fun stroke(color: Int, width: Float, alpha: Float = 1f) = pen.apply {
        this.color = color
        this.alpha = ((color ushr 24) * alpha).toInt()
        style = Paint.Style.STROKE
        strokeWidth = width
    }

    private fun failed(slot: List<WatchDay.Event>) = slot.any { it.type == "RESTART_FAILED" }

    /** The hand is at now, a little before the end of this quarter hour. */
    private val nowAge = day.age(day.now)

    /** Angle of an age on a 24-hour clock with midnight on top. */
    private fun angle(age: Float): Double {
        val minutes = day.now.hour * 60 + day.now.minute
        return (minutes / 1440.0 - (nowAge - age)) * 2 * PI - PI / 2
    }

    /** [outer] is where the longest restart ends. */
    private fun round(canvas: Canvas, cx: Float, cy: Float, outer: Float) {
        val r = outer / 1.3f
        val k = r / (100 * dp) // Everything keeps the proportions it has in the app.
        fun tick(age: Float, from: Float, to: Float, paint: Paint) {
            val a = angle(age)
            val x = cos(a).toFloat()
            val y = sin(a).toFloat()
            canvas.drawLine(cx + x * (r + from), cy + y * (r + from), cx + x * (r + to), cy + y * (r + to), paint)
        }
        val u = dp * k
        picked?.let {
            val from = Math.toDegrees(angle(it.start)).toFloat()
            canvas.drawArc(RectF(cx - r - 6 * u, cy - r - 6 * u, cx + r + 6 * u, cy + r + 6 * u), from,
                (it.endInclusive - it.start) * 360, false, stroke(colors.mark, 26 * u, 0.22f))
        }
        for ((i, slot) in day.slots.withIndex()) {
            val age = i.toFloat() / WatchDay.SLOTS
            val fade = 0.35f + 0.65f * min(age / 0.125f, 1f)
            val alpha = fade * (if (day.ready) 1f else 0.6f)
            if (slot.isEmpty()) {
                tick(age, 0f, 7 * u, stroke(colors.tick, max(1.5f * u, dp), alpha))
            } else {
                val length = (7 + 4.6f * min(slot.size, 5)) * u
                val color = if (!day.ready) colors.tick else if (failed(slot)) colors.bad else colors.mark
                tick(age, 0f, length, stroke(color, max(3.5f * u, 2.2f * dp), alpha))
                if (failed(slot)) tick(age, length + 5.5f * u, length + 5.6f * u, stroke(colors.bad, 3.8f * u, alpha))
            }
        }
        for (o in day.outages) {
            val from = Math.toDegrees(angle(day.age(o.from))).toFloat()
            val sweep = max((day.age(o.to) - day.age(o.from)) * 360, 0.6f)
            val at = r - 8 * u
            canvas.drawArc(RectF(cx - at, cy - at, cx + at, cy + at), from, sweep, false,
                stroke(colors.bad, max(3.5f * u, 2.2f * dp)))
        }
        if (day.ready) {
            val hand = if (words.bad) colors.bad else colors.ink
            tick(nowAge, -19 * u, -8 * u, stroke(hand, max(2 * u, 1.4f * dp)))
            tick(nowAge, -8 * u, -7.9f * u, stroke(hand, 6 * u))
        }

        // Tells it from a 12-hour clock.
        val number = max(9 * u, 9 * dp)
        for (hour in if (r < 48 * dp) emptyList() else listOf(0, 12)) {
            val back = (day.now.hour * 60 + day.now.minute - hour * 60 + 1440) % 1440 / 1440f
            if (back < 0.04f || back > 0.96f) continue
            val up = if (hour == 0) -1 else 1
            text(canvas, "%02d".format(hour), cx, cy + up * (r - 15 * u) + number * 0.36f, plain, number, colors.soft)
        }

        // The words, as tall as they need to be and in the middle.
        val room = r * 1.42f
        val title = fit(words.title, strong, min(36 * dp, r * 0.36f), room)
        val small = min(18 * dp, r * 0.2f)
        val notes = words.notes.take(if (words.action == null) 2 else 1)
        val buttonHeight = if (words.action == null) 0f else min(48 * dp, r * 0.46f)
        val gap = small * 0.35f
        val total = title * 1.1f + notes.size * small * 1.3f + (if (buttonHeight > 0) buttonHeight + gap * 1.6f else 0f)
        var y = cy - total / 2 + title * 0.92f
        text(canvas, words.title, cx, y, strong, title, colors.ink)
        y += title * 0.28f
        for (whole in notes) {
            y += small * 1.18f
            // The app's name matters more than how long, if both would be tiny.
            val note = if (fit(whole, plain, small, room) < 10.5f * dp) whole.substringBefore(" · ") else whole
            text(canvas, note, cx, y, plain, fit(note, plain, small, room), if (words.bad) colors.bad else colors.soft)
        }
        if (words.action != null) {
            y += gap * 2.2f
            pill(canvas, words.action, cx, y + buttonHeight / 2, buttonHeight, small * 1.1f)
        }
    }

    private fun line(canvas: Canvas, w: Float, h: Float) {
        val left = 20 * dp
        val right = w - 20 * dp
        // Low ones have no room for the hours.
        val low = h < 76 * dp
        val base = h - if (low) 15 * dp else max(27 * dp, h * 0.27f)
        val x = { age: Float -> left + (right - left) * age }
        picked?.let {
            canvas.drawRoundRect(x(it.start), base - 22 * dp, x(it.endInclusive), base + 9 * dp, 6 * dp, 6 * dp,
                fill(colors.mark and 0x00FFFFFF or (0x38 shl 24)))
        }
        for ((i, slot) in day.slots.withIndex()) {
            val age = i.toFloat() / WatchDay.SLOTS
            val alpha = (0.35f + 0.65f * min(age / 0.125f, 1f)) * (if (day.ready) 1f else 0.6f)
            if (slot.isEmpty()) {
                canvas.drawLine(x(age), base, x(age), base - 5 * dp, stroke(colors.tick, 1.1f * dp, alpha))
            } else {
                val top = base - (5 + (if (low) 1.8f else 3.1f) * min(slot.size, 5)) * dp
                val color = if (!day.ready) colors.tick else if (failed(slot)) colors.bad else colors.mark
                canvas.drawLine(x(age), base, x(age), top, stroke(color, 2.9f * dp, alpha))
                if (failed(slot)) canvas.drawPoint(x(age), top - 4.5f * dp, stroke(colors.bad, 3.2f * dp, alpha))
            }
        }
        for (o in day.outages) {
            val from = x(day.age(o.from))
            canvas.drawLine(from, base + 5.5f * dp, max(x(day.age(o.to)), from + 0.1f), base + 5.5f * dp,
                stroke(colors.bad, 3 * dp))
        }
        for (hour in if (low) emptyList() else listOf(0, 6, 12, 18)) {
            val back = (day.now.hour * 60 + day.now.minute - hour * 60 + 1440) % 1440 / 1440f
            if (back < 0.05f || back > 0.95f) continue // The hand, and the end of the line, need the room.
            text(canvas, "%02d".format(hour), x(nowAge - back), base + 18 * dp, plain, 10 * dp, colors.soft)
        }
        if (day.ready) {
            canvas.drawPoint(x(nowAge), base + 5.5f * dp, stroke(if (words.bad) colors.bad else colors.ink, 6 * dp))
        }

        val middle = if (low) 18 * dp else (base - 24 * dp) / 2 + 3 * dp
        var end = right
        if (words.action != null) {
            val size = 13 * dp
            type.typeface = strong
            type.textSize = size
            val width = type.measureText(words.action) + 32 * dp
            pill(canvas, words.action, right - width / 2 + 6 * dp, middle, min(34 * dp, middle * 1.5f), size)
            end = right - width - 4 * dp
        }
        val size = fit(words.title, strong, (if (low) 16 else 20) * dp, (end - left) * 0.62f)
        text(canvas, words.title, left, middle + size * 0.36f, strong, size, colors.ink, Paint.Align.LEFT)
        type.textSize = size
        val from = left + type.measureText(words.title) + 12 * dp
        val note = words.notes.take(if (words.action == null) 2 else 1).joinToString(" · ")
        val small = fit(note, plain, 12.5f * dp, end - from)
        if (small < 9.5f * dp) return // Better left out than too small to read.
        text(canvas, note, end, middle + size * 0.34f, plain, small,
            if (words.bad) colors.bad else colors.soft, Paint.Align.RIGHT)
    }

    private fun pill(canvas: Canvas, label: String, cx: Float, cy: Float, height: Float, size: Float) {
        type.typeface = strong
        type.textSize = size
        val half = type.measureText(label) / 2 + height * 0.5f
        val rect = RectF(cx - half, cy - height / 2, cx + half, cy + height / 2)
        canvas.drawRoundRect(rect, height / 2, height / 2, fill(colors.bad))
        text(canvas, label, cx, cy + size * 0.36f, strong, size, colors.onBad)
    }

    private fun text(
        canvas: Canvas, words: String, x: Float, y: Float, face: Typeface, size: Float, color: Int,
        align: Paint.Align = Paint.Align.CENTER,
    ) {
        type.typeface = face
        type.textSize = size
        type.color = color
        type.textAlign = align
        // Inter needs less space at larger sizes, as in the app's own titles.
        type.letterSpacing = if (face === strong && size > 15 * dp) -0.02f else 0f
        canvas.drawText(words, x, y, type)
        type.textAlign = Paint.Align.LEFT
        type.letterSpacing = 0f
    }

    /** The largest size up to [size] at which it is no wider than [room]. */
    private fun fit(words: String, face: Typeface, size: Float, room: Float): Float {
        type.typeface = face
        type.textSize = size
        val width = type.measureText(words)
        return if (width <= room || width == 0f) size else size * room / width
    }
}
