package me.skln.servicekeeper

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar

class BackgroundJobsTest {
    private val hour = 3_600_000L
    private fun at(day: Int, hour: Int) = Calendar.getInstance().apply {
        clear()
        set(2026, Calendar.JUNE, day, hour, 0) // 1 June 2026 is a Monday, without clock changes nearby
    }

    @Test
    fun jobsRunAtNine() {
        assertEquals(hour, DartWorker.untilNext(at(3, 20), weekly = false))
        assertEquals(24 * hour, DartWorker.untilNext(at(3, 21), weekly = false))
        assertEquals(hour, DartWorker.untilNext(at(1, 20), weekly = true))
        assertEquals(7 * 24 * hour, DartWorker.untilNext(at(1, 21), weekly = true))
    }

    @Test
    fun onlyOldAutomaticBackupsAreDeleted() {
        val auto = (10..21).map { "service_keeper_auto_202606${it}_210000.json" }
        val others = listOf("service_keeper_backup_20200101_000000.json", "photo.jpg", "service_keeper_auto_x.txt")
        assertEquals(auto.take(2).toSet(), BackupFolders.surplus(auto + others).toSet())
        assertTrue(BackupFolders.surplus(auto.take(10) + others).isEmpty())
    }
}
