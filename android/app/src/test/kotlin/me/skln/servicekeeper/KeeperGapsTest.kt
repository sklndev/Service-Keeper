package me.skln.servicekeeper

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class KeeperGapsTest {
    private val hour = 3_600_000L

    @Test
    fun `starts at the recorded exit, not at the older heartbeat`() {
        assertEquals("${2 * hour},${3 * hour},stopped",
            KeeperGaps.gap(hour, 3 * hour, 0, 2 * hour to "stopped"))
    }

    @Test
    fun `without a record it starts at the heartbeat, and a reboot explains it`() {
        assertEquals("$hour,${3 * hour},off", KeeperGaps.gap(hour, 3 * hour, 2 * hour, null))
        assertEquals("$hour,${3 * hour},unknown", KeeperGaps.gap(hour, 3 * hour, 0, null))
    }

    @Test
    fun `a quick restart is not a gap`() {
        assertNull(KeeperGaps.gap(hour, hour + 30_000, 0, null))
    }

    @Test
    fun `keeps the newest gaps only`() {
        val raw = (1..200).joinToString("\n") { "$it,$it,off" }
        val lines = KeeperGaps.appended(raw, "9,9,crash").split("\n")
        assertEquals(200, lines.size)
        assertEquals("2,2,off", lines.first())
        assertEquals("9,9,crash", lines.last())
        assertEquals("1,2,off", KeeperGaps.appended(null, "1,2,off"))
    }
}
