package com.shaunkleyn.service_keeper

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
}
