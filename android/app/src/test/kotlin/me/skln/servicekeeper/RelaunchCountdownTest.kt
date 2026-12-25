package me.skln.servicekeeper

import org.junit.Assert.assertEquals
import org.junit.Test

class RelaunchCountdownTest {
    private fun run(vararg joins: Pair<Int, String>): List<Int> {
        val timer = RelaunchCountdown.Timer(seconds = 10, least = 5)
        val apps = mutableSetOf("a")
        val shown = mutableListOf<Int>()
        while (true) {
            joins.filter { it.first == shown.size }.forEach { apps += it.second }
            shown += timer.next(apps) ?: return shown
        }
    }

    @Test
    fun countsDownFromTen() = assertEquals((10 downTo 1).toList(), run())

    @Test
    fun anAppJoiningLateGetsFiveSeconds() {
        assertEquals((10 downTo 2) + (5 downTo 1), run(9 to "b"))
        assertEquals("early joiners add nothing", (10 downTo 1).toList(), run(3 to "b"))
    }

    @Test
    fun theSameAppNeverAddsTimeTwice() =
        assertEquals((10 downTo 2) + (5 downTo 1), run(9 to "b", 11 to "b", 12 to "a"))
}
