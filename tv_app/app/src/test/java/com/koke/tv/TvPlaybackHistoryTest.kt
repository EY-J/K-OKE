package com.koke.tv

import org.junit.Assert.*
import org.junit.Test

class TvPlaybackHistoryTest {
    @Test fun lateDurationEnrichesOriginalEntryEvenAfterCompletion() {
        val file = MemoryFile()
        val history = TvPlaybackHistory("session", file) { 1234 }
        val started = playing(1).copy(durationMs = 0)
        assertNotNull(history.record(started))
        assertTrue(history.updateDuration("play-1", "ki6GPleDNPg", 180_000))
        assertFalse(history.updateDuration("play-1", "ki6GPleDNPg", 0))
        assertFalse(history.updateDuration("play-1", "ki6GPleDNPg", 190_000))
        assertFalse(history.updateDuration("other", "ki6GPleDNPg", 180_000))
        assertFalse(history.updateDuration("play-1", "aS2mCY0o12k", 180_000))
        assertEquals(2, history.snapshot().first)
        val entry = history.snapshot().second.single()
        assertEquals(1234, entry.playedAtMs)
        assertEquals(180_000, entry.durationMs)
        assertEquals("Song 1", entry.title)
        assertEquals(180_000, TvPlaybackHistory("session", file).snapshot().second.single().durationMs)
    }

    @Test fun failedDurationWriteDoesNotChangeHistory() {
        val file = MemoryFile()
        val history = TvPlaybackHistory("session", file)
        assertNotNull(history.record(playing(1).copy(durationMs = 0)))
        file.fail = true
        assertFalse(history.updateDuration("play-1", "ki6GPleDNPg", 120_000))
        assertEquals(0, history.snapshot().second.single().durationMs)
        file.fail = false
        assertTrue(history.updateDuration("play-1", "ki6GPleDNPg", 120_000))
    }
    private class MemoryFile : TvPlaybackHistoryPersistence {
        var bytes: ByteArray? = null
        var fail = false
        override fun read(): ByteArray? = bytes?.copyOf()
        override fun write(bytes: ByteArray) {
            if (fail) throw IllegalStateException("unavailable")
            this.bytes = bytes.copyOf()
        }
    }

    private fun playing(index: Int, state: String = "playing") = TvPlaybackSnapshot(
        index.toLong(), "play-$index",
        TvQueueEntry("song-$index", "ki6GPleDNPg", "Song $index", "Artist", "Channel",
            "phone", "Phone", 0, "Singer"), state, 0, 12345)

    @Test fun onlyConfirmedPlayingIsRecordedAndDuplicateCallbacksAreIgnored() {
        val file = MemoryFile()
        val history = TvPlaybackHistory("session", file) { 1234 }
        assertNull(history.record(playing(1, "loading")))
        assertNull(history.record(playing(1, "error")))
        assertTrue(history.snapshot().second.isEmpty())
        assertNotNull(history.record(playing(1)))
        assertNull(history.record(playing(1)))
        assertEquals(1, history.snapshot().second.size)
        assertEquals(1, history.snapshot().first)
        assertNotNull(history.record(playing(2)))
        assertEquals(listOf("play-2", "play-1"), history.snapshot().second.map { it.playbackId })
        assertEquals(2, TvPlaybackHistory("session", file).snapshot().second.size)
    }

    @Test fun historyIsBoundedSessionScopedAndFailedWriteDoesNotAdvance() {
        val file = MemoryFile()
        val history = TvPlaybackHistory("session", file)
        file.fail = true
        assertNull(history.record(playing(0)))
        assertEquals(0, history.snapshot().first)
        file.fail = false
        (0..60).forEach { assertNotNull(history.record(playing(it))) }
        assertEquals(50, history.snapshot().second.size)
        assertEquals("play-60", history.snapshot().second.first().playbackId)
        assertEquals("play-11", history.snapshot().second.last().playbackId)
        assertThrows(IllegalArgumentException::class.java) {
            TvPlaybackHistory("other-session", file)
        }
    }
}
