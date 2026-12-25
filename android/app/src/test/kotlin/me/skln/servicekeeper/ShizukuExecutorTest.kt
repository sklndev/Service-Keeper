package me.skln.servicekeeper

import org.junit.Assert.assertEquals
import org.junit.Test

class ShizukuExecutorTest {

    @Test
    fun recordsWithoutLiveProcessAreNotRunning() {
        val output = """
            |  * ServiceRecord{fd9fefb u0 com.example.app/.DeadService c:com.android.shell}
            |    app=null
            |  * ServiceRecord{e3778cd u0 com.example.app/.LiveService c:com.example.app}
            |    app=ProcessRecord{4c86216 25392:com.example.app/u0a494}
        """.trimMargin()
        assertEquals(
            listOf("com.example.app" to "com.example.app.LiveService"),
            ShizukuExecutor.parseDumpsysServices(output)
        )
    }

    @Test
    fun readsTheListenersAndroidLetsIn() {
        val output = """
            |    All notification listeners (2) enabled for current profiles:
            |      ComponentInfo{com.a/com.a.Listener}
            |      ComponentInfo{com.b/other.Listener}
            |    Live notification listeners (1):
            |      ManagedServiceInfo[component=ComponentInfo{com.c/com.c.Listener}]
        """.trimMargin()
        assertEquals(setOf("com.a/com.a.Listener", "com.b/other.Listener"), ShizukuExecutor.parseListeners(output))
        assertEquals(null, ShizukuExecutor.parseListeners("something else"))
    }
}
