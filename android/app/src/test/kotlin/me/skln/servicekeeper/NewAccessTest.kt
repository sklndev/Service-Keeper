package me.skln.servicekeeper

import org.junit.Assert.assertEquals
import org.junit.Test

class NewAccessTest {
    @Test
    fun `asks once, and never about what was there first or is watched`() {
        val old = setOf("a/A")
        assertEquals(emptySet<String>() to old, NewAccess.compare(old, null, emptySet()))
        val now = setOf("a/A", "b/B", "c/C")
        assertEquals(setOf("b/B") to now, NewAccess.compare(now, old, setOf("c/C")))
        assertEquals(emptySet<String>() to now, NewAccess.compare(now, now, emptySet()))
        // Taken away for a while and given back, as Android itself does.
        assertEquals(emptySet<String>() to now, NewAccess.compare(old, now, emptySet()))
    }
}
