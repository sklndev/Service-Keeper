package me.skln.servicekeeper

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class UnstartableServicesTest {
    @Test
    fun appRelaunchIsWorthATryUnlessItAlreadyFailed() {
        assertFalse(UnstartableServices.applies(null, appRestartEnabled = false))
        assertTrue(UnstartableServices.applies(false, appRestartEnabled = false))
        assertFalse(UnstartableServices.applies(false, appRestartEnabled = true))
        assertTrue(UnstartableServices.applies(true, appRestartEnabled = true))
    }
}
