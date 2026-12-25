package me.skln.servicekeeper

import me.skln.servicekeeper.AccessGuard.Answer
import org.junit.Assert.assertEquals
import org.junit.Test

class AccessGuardTest {
    private val minute = 60_000L

    @Test
    fun pausesAfterThreeQuickTriesThenStartsAfresh() {
        val guard = AccessGuard()
        assertEquals(
            listOf(Answer.GO, Answer.GO, Answer.LAST, Answer.WAIT, Answer.WAIT),
            listOf(0L, 1L, 2L, 3L, 61L).map { guard.ask("a/b", it * minute) }
        )
        assertEquals(Answer.GO, guard.ask("a/b", 63 * minute))
        assertEquals(Answer.GO, guard.ask("other/b", 3 * minute))
    }

    @Test
    fun anOccasionalLossIsAlwaysPutBack() {
        val guard = AccessGuard()
        for (i in 0L..20L) assertEquals(Answer.GO, guard.ask("a/b", i * 6 * minute))
    }
}
