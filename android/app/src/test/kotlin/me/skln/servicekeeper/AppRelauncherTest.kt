package me.skln.servicekeeper

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AppRelauncherTest {
    private val commands = mutableListOf<String>()
    private var refused = setOf<String>()
    private var clock = 0L
    private var dumpsys = ""
    private var restoreWorks = true

    private fun relauncher(previous: Pair<String, String>?) = AppRelauncher(
        exec = { command ->
            commands += command
            when {
                command.startsWith("dumpsys") -> dumpsys
                command.startsWith("CLASSPATH") -> if (restoreWorks) TaskOrder.DONE else "Exception"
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

    private fun screens() = commands.filterNot { it.startsWith("cmd package") || it.startsWith("dumpsys") }
        .map { it.substringAfter("-n ").trim('\'') }

    @Test
    fun returnsToThePreviousScreen() {
        assertTrue(relauncher("a.b" to "a.b.Main").relaunch("x.y", "sk.apk"))
        assertEquals(listOf("x.y/.Launcher", "a.b/a.b.Main"), screens())
    }

    @Test
    fun returnsThroughTheLauncherWhenTheScreenIsPrivate() {
        refused = setOf("a.b.Private")
        assertTrue(relauncher("a.b" to "a.b.Private").relaunch("x.y", "sk.apk"))
        assertEquals(listOf("x.y/.Launcher", "a.b/a.b.Private", "a.b/.Launcher"), screens())
    }

    @Test
    fun goesHomeWhenThePreviousAppCannotBeOpened() {
        refused = setOf("a.b/")
        assertTrue(relauncher("a.b" to "a.b.Private").relaunch("x.y", "sk.apk"))
        assertEquals("input keyevent 3", screens().last())
    }

    @Test
    fun launchesAnAppOnceForServicesStoppedTogether() {
        val relauncher = relauncher(null)
        repeat(8) { assertTrue(relauncher.relaunch("x.y", "sk.apk")) }
        assertEquals(1, screens().count { it == "x.y/.Launcher" })
        clock += 15_000
        relauncher.relaunch("x.y", "sk.apk")
        assertEquals(2, screens().count { it == "x.y/.Launcher" })
    }

    @Test
    fun announcesTheLaunchBeforeReturning() {
        var screensWhenAnnounced = listOf<String>()
        relauncher("a.b" to "a.b.Main").relaunch("x.y", "sk.apk") { screensWhenAnnounced = screens() }
        assertEquals(listOf("x.y/.Launcher"), screensWhenAnnounced)
    }

    @Test
    fun reportsARefusedLaunch() {
        refused = setOf("x.y/")
        val relauncher = relauncher(null)
        assertFalse(relauncher.relaunch("x.y", "sk.apk") { throw AssertionError("announced a refused launch") })
        assertFalse(relauncher.relaunch("x.y", "sk.apk"))
    }

    private fun task(id: Int, what: String, mode: String = "fullscreen") =
        "  * Task{ab12 #$id $what U=0 visible=${id == 7} mode=$mode translucent=false sz=1}\n"
    private val waze = task(7, "type=standard A=10001:com.waze")
    private val home = task(1, "type=home") + "    * Task{cd34 #9 type=home I=l/.L U=0 rootTaskId=1 mode=fullscreen}\n"
    private fun display(vararg tasks: String) = "ACTIVITY\nDisplay #0 (top to bottom):\n${tasks.joinToString("")}" +
        "\nDisplay #2 (top to bottom):\n${task(50, "type=standard A=1:other")}"

    @Test
    fun restoresTheOpenWindowsInsteadOfStartingTheAppAgain() {
        dumpsys = display(waze, home)
        assertTrue(relauncher("com.waze" to "com.waze.Main").relaunch("x.y", "sk.apk"))
        assertEquals(
            listOf("x.y/.Launcher", "CLASSPATH='sk.apk' app_process / me.skln.servicekeeper.TaskOrder 1200 1 7"),
            screens()
        )
    }

    @Test
    fun startsThePreviousAppWhenWindowsCannotBeRestored() {
        dumpsys = display(waze, home)
        restoreWorks = false
        assertTrue(relauncher("com.waze" to "com.waze.Main").relaunch("x.y", "sk.apk"))
        assertEquals("com.waze/com.waze.Main", screens().last())
    }

    @Test
    fun staysInTheRelaunchedAppIfItWasAlreadyOpen() {
        assertTrue(relauncher("x.y" to "x.y.Detail").relaunch("x.y", "sk.apk"))
        assertEquals(listOf("x.y/.Launcher"), screens())
    }

    @Test
    fun picksTheWindowsToRestore() {
        val pinned = task(8, "type=standard A=1:video", mode = "pinned")
        val unusedSplit = task(5, "name=SplitRoot type=undefined")
        val usedSplit = task(7, "name=SplitRoot type=undefined")
        fun parse(vararg tasks: String) = TaskOrder.parse(display(*tasks), "x.y")
        assertEquals(listOf(1, 7), parse(pinned, waze, unusedSplit, home))
        assertEquals(listOf(1, 7), parse(usedSplit, home))
        assertEquals(listOf(1), parse(home, waze))
        assertEquals(listOf(3), parse(task(3, "type=standard A=10002:x.y"), waze))
        assertEquals(listOf(7), parse(waze))
        assertEquals(emptyList<Int>(), TaskOrder.parse("", "x.y"))
    }
}
