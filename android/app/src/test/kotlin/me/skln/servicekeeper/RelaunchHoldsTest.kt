package me.skln.servicekeeper

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class RelaunchHoldsTest {
    private val now = 1_000_000_000L
    private val quarter = 15 * 60_000L

    @Test
    fun postponedAppIsFreeAgainAfterFifteenMinutes() {
        val value = "${now + quarter} a.b.Service"
        assertEquals(Relaunch.POSTPONED, RelaunchHolds.parse(value, now))
        assertEquals(Relaunch.POSTPONED, RelaunchHolds.parse(value, now + quarter - 1))
        assertNull(RelaunchHolds.parse(value, now + quarter))
    }

    @Test
    fun settingTheClockBackDoesNotExtendAPostponement() {
        assertNull(RelaunchHolds.parse("${now + quarter} a.b.Service", now - 1))
    }

    @Test
    fun cancelledAppStaysHeld() {
        assertEquals(Relaunch.CANCELLED, RelaunchHolds.parse("${Long.MAX_VALUE} a.b.Service", now))
    }

    @Test
    fun missingOrBrokenValuesHoldNothing() {
        assertNull(RelaunchHolds.parse(null, now))
        assertNull(RelaunchHolds.parse("x", now))
    }
}
