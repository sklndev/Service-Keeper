package me.skln.servicekeeper

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDateTime

class WidgetTest {
    private val now = LocalDateTime.of(2026, 12, 26, 9, 0)

    @Test fun `a part of the dial is the latest one that has begun`() {
        // Around midnight, around 9 which is running, and around noon which is still to come.
        assertEquals(LocalDateTime.of(2026, 12, 25, 22, 30), WidgetWindow.onDial(0, now).first)
        assertEquals(LocalDateTime.of(2026, 12, 26, 7, 30), WidgetWindow.onDial(3, now).first)
        assertEquals(LocalDateTime.of(2026, 12, 25, 10, 30), WidgetWindow.onDial(4, now).first)
        for (part in 0 until WidgetWindow.PARTS) {
            val from = WidgetWindow.onDial(part, now).first
            assertTrue(from <= now && from > now.minusDays(1))
        }
    }

    @Test fun `the timeline's parts cover the last day`() {
        assertEquals(now.minusHours(24), WidgetWindow.onLine(0, now).first)
        assertEquals(now, WidgetWindow.onLine(7, now).second)
    }

    @Test fun `the widget follows the app unless told otherwise`() {
        val app = mapOf("style" to "oreo", "backdrop" to "mesh", "themeMode" to "dark")::get
        val same = WidgetLook.resolve(app, null, null, true, null)
        assertEquals(listOf("oreo", "mesh", "dark", "auto"), listOf(same.style, same.backdrop, same.mode, same.shape))
        val own = WidgetLook.resolve(app, "kitkat", "plain", false, "timeline")
        assertEquals(listOf("kitkat", "plain"), listOf(own.style, own.backdrop))
        assertTrue(WidgetLook.resolve({ null }, "kitkat", null, true, null).dark(systemDark = false))
    }
}
