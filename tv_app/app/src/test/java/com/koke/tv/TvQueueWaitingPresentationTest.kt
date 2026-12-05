package com.koke.tv

import org.junit.Assert.*
import org.junit.Test

class TvQueueWaitingPresentationTest {
    private fun song(id: String, video: String, singer: String = "Alex") = TvQueueEntry(
        id, video, "Song $id", "Artist $id", "Channel", "phone", "Requester", 1L, singer)

    private fun played(id: String, video: String, duration: Long, at: Long) = TvPlayedSong(
        id, video, "Song $id", "Artist $id", "Channel", at, duration)

    private fun current(status: String = "playing", position: Long = 60_000L,
        duration: Long = 180_000L) = TvPlaybackSnapshot(3L, "playback-1",
            song("current", "aaaaaaaaaaa"), status, position, duration)

    @Test fun estimatesUseRemainingTimeAndFifoPredecessorsOnly() {
        val first = song("one", "bbbbbbbbbbb")
        val second = song("two", "ccccccccccc", "Jamie")
        val third = song("three", "ddddddddddd", "Alex")
        val queue = listOf(first, second, third)
        val history = listOf(played("old-1", first.videoId, 240_000L, 1L),
            played("old-2", second.videoId, 180_000L, 2L))
        val rows = tvQueueWaitingRows(queue, current(), history)
        assertEquals(listOf("Est. wait: about 2 min", "Est. wait: about 6 min",
            "Est. wait: about 9 min"), rows.map { it.waitLabel })
        assertEquals(listOf("one", "two", "three"), rows.map { it.id })
        assertEquals(listOf("Alex", "Jamie", "Alex"), rows.map { it.singer })
        assertEquals(queue, listOf(first, second, third))
    }

    @Test fun addRemoveReorderAndSkipRecalculateWithoutChangingQueue() {
        val a = song("a", "bbbbbbbbbbb")
        val b = song("b", "ccccccccccc")
        val history = listOf(played("old-a", a.videoId, 120_000L, 1L),
            played("old-b", b.videoId, 240_000L, 2L))
        assertEquals("Est. wait: about 4 min",
            tvQueueWaitingRows(listOf(a, b), current(), history)[1].waitLabel)
        assertEquals("Est. wait: about 2 min",
            tvQueueWaitingRows(listOf(b, a), current(), history)[0].waitLabel)
        assertEquals("Est. wait: about 2 min",
            tvQueueWaitingRows(listOf(b), current(), history)[0].waitLabel)
        assertEquals("Est. wait: about 5 min",
            tvQueueWaitingRows(listOf(b, a),
                current(position = 120_000L), history)[1].waitLabel)
    }

    @Test fun pauseUnknownDurationsAndIdleNeverGuess() {
        val a = song("a", "bbbbbbbbbbb")
        val b = song("b", "ccccccccccc")
        assertEquals("Paused · about 2 min after resume",
            tvQueueWaitingRows(listOf(a), current(status = "paused"), emptyList())[0].waitLabel)
        assertEquals("Paused · about 1 min after resume",
            tvQueueWaitingRows(listOf(a), current(status = "paused", position = 180_000L),
                emptyList())[0].waitLabel)
        assertEquals("Estimate unavailable",
            tvQueueWaitingRows(listOf(a), current(duration = 0), emptyList())[0].waitLabel)
        assertEquals("Estimate unavailable",
            tvQueueWaitingRows(listOf(a, b), current(), emptyList())[1].waitLabel)
        val idle = TvPlaybackSnapshot(4L, null, null, "idle", 0, 0)
        assertEquals("Up next", tvQueueWaitingRows(listOf(a), idle, emptyList())[0].waitLabel)
        assertEquals("Estimate unavailable",
            tvQueueWaitingRows(listOf(a, b), idle, emptyList())[1].waitLabel)
    }

    @Test fun currentSongIsNotDoubleCounted() {
        val active = song("current", "aaaaaaaaaaa")
        val next = song("next", "bbbbbbbbbbb")
        val rows = tvQueueWaitingRows(listOf(active, next), current(), emptyList())
        assertEquals(listOf("next"), rows.map { it.id })
        assertEquals("Est. wait: about 2 min", rows.single().waitLabel)
    }
}
