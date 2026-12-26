package me.skln.servicekeeper

import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.LocalDateTime

class WatchDayTest {
    private val noon = LocalDateTime.of(2026, 12, 25, 12, 0)
    private fun event(minute: Long, type: String, cls: String = "S") =
        WatchDay.Event(noon.plusMinutes(minute), "a", cls, type)

    private fun outages(vararg events: WatchDay.Event, stopped: Set<String> = emptySet()) =
        WatchDay.outages(events.toList(), noon.plusMinutes(600), stopped)
            .map { Triple(java.time.Duration.between(noon, it.from).toMinutes(),
                java.time.Duration.between(noon, it.to).toMinutes(), it.open) }

    @Test
    fun `outages follow the same rules as in the app`() {
        assertEquals(listOf(Triple(0L, 30L, false)), outages(
            event(0, "DETECTED_STOPPED"), event(0, "RESTART_FAILED"), event(15, "DETECTED_STOPPED"),
            event(15, "RESTART_FAILED"), event(30, "RESTART_SUCCESS"), event(90, "RESTART_SUCCESS")))
        assertEquals(listOf(Triple(0L, 15L, false), Triple(300L, 301L, false)), outages(
            event(0, "DETECTED_STOPPED"), event(15, "DETECTED_STOPPED"),
            event(300, "DETECTED_STOPPED"), event(301, "RESTART_SUCCESS")))
        assertEquals(listOf(Triple(500L, 600L, true)),
            outages(event(500, "DETECTED_STOPPED"), stopped = setOf("a/S")))
    }

    @Test
    fun `counts the day in quarter hours up to now`() {
        val now = noon.plusMinutes(7)
        val day = WatchDay(now, true, 1, emptyList(), listOf(
            WatchDay.Event(now, "a", "S", "RESTART_SUCCESS"),
            WatchDay.Event(now.minusMinutes(20), "a", "S", "RESTART_FAILED"),
            WatchDay.Event(now.minusHours(23), "a", "S", "RESTART_SUCCESS"),
            WatchDay.Event(now.minusHours(24), "a", "S", "RESTART_SUCCESS"),
        ), emptyList())
        assertEquals(listOf(3, 94, 95), day.slots.indices.filter { day.slots[it].isNotEmpty() })
        assertEquals(2, day.done)
        assertEquals(0.995f, day.age(now), 0.003f)
    }
}
