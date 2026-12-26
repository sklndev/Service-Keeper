package me.skln.servicekeeper

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class RelaunchHoldsTest {
    private val now = 1_000_000_000L
    private val quarter = 15 * 60_000L

    @Test
    fun postponedAppIsFreeAgainAfterFifteenMinutes() {
        val value = "${now + quarter} a.b.Service"
        assertTrue(RelaunchHolds.isActive(value, now))
        assertTrue(RelaunchHolds.isActive(value, now + quarter - 1))
        assertFalse(RelaunchHolds.isActive(value, now + quarter))
    }

    @Test
    fun settingTheClockBackDoesNotExtendAPostponement() {
        assertFalse(RelaunchHolds.isActive("${now + quarter} a.b.Service", now - 1))
    }

    @Test
    fun cancelledAppStaysHeld() {
        assertTrue(RelaunchHolds.isActive("${Long.MAX_VALUE} a.b.Service", now))
    }

    @Test
    fun uselessRelaunchIsTriedAgainAfterADay() {
        val day = RelaunchHolds.USELESS_MS
        val value = "${now + day}"
        assertTrue(RelaunchHolds.isActive(value, now + day - 1, day))
        assertFalse(RelaunchHolds.isActive(value, now + day, day))
    }

    @Test
    fun missingOrBrokenValuesHoldNothing() {
        assertFalse(RelaunchHolds.isActive(null, now))
        assertFalse(RelaunchHolds.isActive("x", now))
    }

    @Test
    fun runningAgainEndsACancelButNotASnooze() {
        assertTrue(RelaunchHolds.endsWhenRun("${Long.MAX_VALUE} a.b.Service a.b.Other", "a.b.Other"))
        assertFalse(RelaunchHolds.endsWhenRun("${Long.MAX_VALUE} a.b.Service", "a.b.Other"))
        assertFalse(RelaunchHolds.endsWhenRun("${now + quarter} a.b.Service", "a.b.Service"))
        assertFalse(RelaunchHolds.endsWhenRun(null, "a.b.Service"))
    }

    @Test
    fun onlyCancelledAndGivenUpServicesWaitToBeSeenRunning() {
        val stored = mapOf(
            "a.cancelled" to "${Long.MAX_VALUE} a.S1 a.S2",
            "a.snoozed" to "${now + quarter} a.S",
            "a.useless/a.S" to "${now + RelaunchHolds.USELESS_MS}"
        )
        assertEquals(setOf("a.cancelled/a.S1", "a.cancelled/a.S2", "a.useless/a.S"), RelaunchHolds.untilRun(stored))
    }
}
