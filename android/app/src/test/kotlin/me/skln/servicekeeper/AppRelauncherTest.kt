package me.skln.servicekeeper

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AppRelauncherTest {
    private val commands = mutableListOf<String>()
    private var refused = setOf<String>()
    private var clock = 0L

    private fun relauncher(previous: Pair<String, String>?) = AppRelauncher(
        exec = { command ->
            commands += command
            when {
                command.startsWith("cmd package") -> "priority=0\n${command.substringAfterLast(' ')}/.Launcher\n"
                refused.any { command.contains(it) } ->
                    "Starting: Intent { }\n\nException occurred while executing 'start':\n" +
                        "java.lang.SecurityException: Permission Denial: not exported from uid 1"
                else -> "Starting: Intent { }"
            }
        },
        foreground = { previous },
        sleep = { clock += it },
        now = { clock },
    )

    private fun screens() = commands.filterNot { it.startsWith("cmd package") }
        .map { it.substringAfter("-n ").trim('\'') }

    @Test
    fun returnsToThePreviousScreen() {
        assertTrue(relauncher("a.b" to "a.b.Main").relaunch("x.y"))
        assertEquals(listOf("x.y/.Launcher", "a.b/a.b.Main"), screens())
    }

    @Test
    fun returnsThroughTheLauncherWhenTheScreenIsPrivate() {
        refused = setOf("a.b.Private")
        assertTrue(relauncher("a.b" to "a.b.Private").relaunch("x.y"))
        assertEquals(listOf("x.y/.Launcher", "a.b/a.b.Private", "a.b/.Launcher"), screens())
    }

    @Test
    fun goesHomeWhenThePreviousAppCannotBeOpened() {
        refused = setOf("a.b/")
        assertTrue(relauncher("a.b" to "a.b.Private").relaunch("x.y"))
        assertEquals("input keyevent 3", screens().last())
    }

    @Test
    fun launchesAnAppOnceForServicesStoppedTogether() {
        val relauncher = relauncher(null)
        repeat(8) { assertTrue(relauncher.relaunch("x.y")) }
        assertEquals(1, screens().count { it == "x.y/.Launcher" })
        clock += 15_000
        relauncher.relaunch("x.y")
        assertEquals(2, screens().count { it == "x.y/.Launcher" })
    }

    @Test
    fun announcesTheLaunchBeforeReturning() {
        var screensWhenAnnounced = listOf<String>()
        relauncher("a.b" to "a.b.Main").relaunch("x.y") { screensWhenAnnounced = screens() }
        assertEquals(listOf("x.y/.Launcher"), screensWhenAnnounced)
    }

    @Test
    fun reportsARefusedLaunch() {
        refused = setOf("x.y/")
        val relauncher = relauncher(null)
        assertFalse(relauncher.relaunch("x.y") { throw AssertionError("announced a refused launch") })
        assertFalse(relauncher.relaunch("x.y"))
    }
}
