package me.skln.servicekeeper

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ForceStopTest {
    private val app = "me.skln.servicekeeper"

    @Test
    fun readsTheStopperFromExitRecords() {
        assertEquals(26801, ForceStop.stopperPid("stop $app due to from pid 26801"))
        assertNull(ForceStop.stopperPid("stop $app due to killDueToPackageUpdate"))
        assertNull(ForceStop.stopperPid(null))
    }

    @Test
    fun readsTheStopperFromTheLog() {
        val line = "         1798089822.663  3567  5548 I ActivityManager: " +
            "Force stopping $app appid=10722 user=0: from pid 26801"
        assertEquals(ForceStop.Stop(1798089822663, 26801), ForceStop.parseLogLine(line, app))
        assertNull(ForceStop.parseLogLine(line, "me.skln"))
        assertNull(ForceStop.parseLogLine(line.replace("from pid 26801", "pkg removed"), app))
        assertNull(ForceStop.parseLogLine("--------- beginning of system", app))
    }

    @Test
    fun ignoresAProcessThatOnlyReusesTheNumber() {
        val now = 1_798_090_000_000
        val day = 86_400_000L
        assertEquals("a.b:daemon", ForceStop.processAt(" 1-14:33:48 a.b:daemon\n", now - day, now))
        assertEquals("a.b", ForceStop.processAt("   17:23 a.b", now - 60_000, now))
        assertNull(ForceStop.processAt("   17:23 a.b", now - day, now))
        assertNull(ForceStop.processAt("", now, now))
    }
}
