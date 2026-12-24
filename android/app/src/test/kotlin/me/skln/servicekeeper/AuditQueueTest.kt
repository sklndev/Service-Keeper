package me.skln.servicekeeper

import org.junit.Assert.assertEquals
import org.junit.Test

class AuditQueueTest {
    private fun event(n: Int, notes: String = "") = """{"ts":"$n","notes":"$notes"}"""

    @Test
    fun appendsToMissingEmptyBrokenAndFilledQueues() {
        for (raw in listOf(null, "", "[]", "[{\"ts\":")) {
            assertEquals("[${event(1)}]", AuditQueue.appended(raw, event(1)))
        }
        assertEquals("[${event(1)},${event(2)}]", AuditQueue.appended("[${event(1)}]", event(2)))
    }

    @Test
    fun trimKeepsTheNewestWholeEvents() {
        // The notes look like the gap between two events, with quotes escaped as in real JSON.
        val tricky = event(3, """},{\"ts\":""")
        val raw = "[${event(1)},${event(2)},$tricky,${event(4)}]"
        assertEquals("[$tricky,${event(4)}]", AuditQueue.trimmed(raw, tricky.length + event(4).length + 4))
        assertEquals("[${event(4)}]", AuditQueue.trimmed(raw, event(4).length + 10))
        assertEquals("[]", AuditQueue.trimmed(raw, 5))
        assertEquals(raw, AuditQueue.trimmed(raw, raw.length))
    }
}
