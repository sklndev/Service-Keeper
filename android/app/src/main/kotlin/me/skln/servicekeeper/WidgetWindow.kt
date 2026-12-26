package me.skln.servicekeeper

import java.time.LocalDateTime

/**
 * The part of the day a tap picks: one of eight, three hours each. A home screen cannot tell where
 * it was touched, so each part has a view of its own.
 */
internal object WidgetWindow {
    const val PARTS = 8
    private const val HOURS = 24L / PARTS

    /** On the dial, part 0 is around midnight and they run clockwise. The latest one that has begun. */
    fun onDial(part: Int, now: LocalDateTime): Pair<LocalDateTime, LocalDateTime> {
        var from = now.toLocalDate().atStartOfDay().plusHours(part * HOURS).minusMinutes(HOURS * 30)
        if (from.isAfter(now)) from = from.minusDays(1)
        else if (!from.plusDays(1).isAfter(now)) from = from.plusDays(1)
        return from to from.plusHours(HOURS)
    }

    /** On the timeline, part 0 is the oldest. */
    fun onLine(part: Int, now: LocalDateTime): Pair<LocalDateTime, LocalDateTime> {
        val from = now.minusHours(24).plusHours(part * HOURS)
        return from to from.plusHours(HOURS)
    }
}
