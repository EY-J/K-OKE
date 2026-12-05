package com.koke.tv

import org.junit.Assert.*
import org.junit.Test

class TvServerRetryPolicyTest {
    @Test fun moreThanEightFailuresStillRetryWithCappedDelayThenResetAfterSuccess() {
        var failures = 0
        val delays = (1..12).map {
            val delay = TvServerRetryPolicy.delayMs(failures)
            failures = TvServerRetryPolicy.nextFailureCount(failures)
            delay
        }
        assertEquals(listOf(1000L, 2000L, 4000L, 8000L, 16000L), delays.take(5))
        assertEquals(12, delays.size)
        assertTrue(delays.drop(5).all { it == 30000L })
        failures = 0 // listenerStarted resets the Activity's counter.
        assertEquals(1000L, TvServerRetryPolicy.delayMs(failures))
    }

    @Test fun listenerRecoversAfterMoreThanEightFailuresWithoutDuplicateCallbacks() {
        val scheduled = mutableListOf<Pair<Runnable, Long>>()
        var attempts = 0
        lateinit var retry: TvServerRetryCoordinator
        retry = TvServerRetryCoordinator(
            postDelayed = { task, delay -> scheduled.add(task to delay) },
            remove = { task -> scheduled.removeAll { it.first == task } },
            retryStart = {
                attempts++
                if (attempts == 10) retry.started() else retry.failed()
            },
        )
        retry.failed()
        retry.failed()
        assertEquals(1, scheduled.size)
        repeat(10) {
            assertEquals(1, scheduled.size)
            val (task, delay) = scheduled.removeAt(0)
            assertTrue(delay in 1_000L..30_000L)
            task.run()
        }
        assertEquals(10, attempts)
        assertTrue(scheduled.isEmpty())
        retry.failed()
        assertEquals(1_000L, scheduled.single().second)
        retry.dispose()
        assertTrue(scheduled.isEmpty())
    }
}
