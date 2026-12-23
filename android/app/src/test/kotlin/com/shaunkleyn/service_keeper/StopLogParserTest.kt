package com.shaunkleyn.service_keeper

import com.shaunkleyn.service_keeper.StopLogParser.Event
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class StopLogParserTest {

    private fun parse(message: String) = StopLogParser.parse("I/ActivityManager( 3567): $message")

    @Test
    fun parsesServiceStops() {
        val expected = Event.ServiceStopped("com.example.app", "com.example.app.BarService")
        assertEquals(expected, parse("  Force stopping service ServiceRecord{5cb4cd0 u0 com.example.app/.BarService c:com.android.shell}"))
        assertEquals(expected, parse("Stopping service: ServiceRecord{5cb4cd0 u0 com.example.app/com.example.app.BarService}"))
        assertEquals(expected, parse("Stopping service due to app idle: u0a128 -59s747ms com.example.app/.BarService"))
    }

    @Test
    fun parsesProcessDeathIncludingNamedProcesses() {
        assertEquals(Event.ProcessDied("com.example.app"), parse("Process com.example.app (pid 17019) has died: cch SVC"))
        assertEquals(Event.ProcessDied("com.example.app"), parse("Process com.example.app:remote (pid 17019) has died: fg  SVC"))
    }

    @Test
    fun parsesSystemKillsIncludingNamedProcesses() {
        assertEquals(Event.ProcessKilled("com.example.app"), parse("Killing 16210:com.example.app/u0a513 (adj 905): stop com.example.app due to from pid 26801"))
        assertEquals(Event.ProcessKilled("com.example.app"), parse("Killing 7949:com.example.app:widget/u0a513 (adj 0): remove task"))
    }

    @Test
    fun ignoresUnrelatedLines() {
        assertNull(parse("Start proc 123:com.example.app/u0a1 for service {com.example.app/.BarService}"))
        assertNull(parse("Killing something else"))
    }
}
