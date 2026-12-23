package me.skln.servicekeeper

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class UiDumpTest {
    private fun node(text: String, desc: String, pkg: String, bounds: String = "[100,200][300,400]") =
        """<node index="0" text="$text" resource-id="" class="android.view.View" package="$pkg" content-desc="$desc" clickable="true" bounds="$bounds" />"""

    @Test
    fun findsExactLabelsInAllowedPackagesOnly() {
        val xml = node("Backup now", "", "old") + node("Backup", "", "other") +
            node("", "Backup", "old", "[0,0][10,20]")
        assertEquals(UiDump.Point(5, 10), UiDump.find(xml, "Backup") { it == "old" })
        assertNull(UiDump.find(xml, "Backup") { it == "missing" })
        assertNull(UiDump.find(xml, "Restore") { true })
    }

    @Test
    fun handlesEscapedLabelsAndSkipsInvisibleElements() {
        assertEquals(UiDump.Point(200, 300), UiDump.find(node("A &amp; B", "", "x"), "A & B") { true })
        assertNull(UiDump.find(node("Backup", "", "x", "[0,0][0,0]"), "Backup") { true })
    }
}
