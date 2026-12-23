package me.skln.servicekeeper

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class CrashReporterTest {
    @Test
    fun largestEntriesGroupsIconsAndHidesAppNames() {
        val entries = CrashReporter.largestEntries(
            mapOf(
                "flutter.app_icon_v1_com.private.app" to "x".repeat(3000),
                "flutter.app_icon_v1_com.other.app" to "x".repeat(3000),
                "flutter.pending_audit_events" to "x".repeat(2048),
            )
        )
        assertEquals(
            listOf("app_icon_v1_*" to "5 KB, 2 entries", "pending_audit_events" to "2 KB, 1 entries"),
            entries
        )
    }

    @Test
    fun longTracesKeepTheirCausesAndTheSectionsAfterThem() {
        val frames = "\tat some.Class.method(File.kt:1)\n".repeat(200)
        val report = "```\nError: a\n${frames}Caused by: b\n$frames```\n### Stored Data\nsizes"
        val fitted = CrashReporter.fitForLink(report)
        assertEquals(16, Regex("\tat ").findAll(fitted).count())
        assertTrue(fitted.contains("Caused by: b"))
        assertTrue(fitted.contains("### Stored Data\nsizes"))
    }

    @Test
    fun longReportsAreCutToFitTheLinkAndCloseTheirCodeBlock() {
        val report = "### Crash\n```\n" + "at some.Class.method(File.kt:1)\n".repeat(500) + "```\n"
        val fitted = CrashReporter.fitForLink(report, 1000)
        assertTrue(CrashReporter.size(fitted) <= 1000)
        assertTrue(fitted.startsWith("### Crash\n```\nat some"))
        assertEquals(2, Regex("(?m)^```$").findAll(fitted).count())
        assertEquals("short", CrashReporter.fitForLink("short", 1000))
    }
}
