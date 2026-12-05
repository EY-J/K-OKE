package com.koke.tv

/** Capped retry delays; callers keep only one pending attempt at a time. */
internal object TvServerRetryPolicy {
    private val delaysMs = longArrayOf(1_000, 2_000, 4_000, 8_000, 16_000, 30_000)
    fun delayMs(failures: Int): Long = delaysMs[failures.coerceIn(0, delaysMs.lastIndex)]
    fun nextFailureCount(failures: Int): Int = (failures + 1).coerceAtMost(delaysMs.size)
}

internal class TvServerRetryCoordinator(
    private val postDelayed: (Runnable, Long) -> Unit,
    private val remove: (Runnable) -> Unit,
    private val retryStart: () -> Unit,
) {
    private var failures = 0
    private var pending: Runnable? = null

    fun failed() {
        if (pending != null) return
        val delay = TvServerRetryPolicy.delayMs(failures)
        failures = TvServerRetryPolicy.nextFailureCount(failures)
        val task = Runnable {
            pending = null
            retryStart()
        }
        pending = task
        postDelayed(task, delay)
    }

    fun foregroundRecovery() { if (failures > 0 && pending == null) failed() }
    fun started() {
        failures = 0
        pending?.let(remove)
        pending = null
    }
    fun dispose() {
        pending?.let(remove)
        pending = null
    }
}
