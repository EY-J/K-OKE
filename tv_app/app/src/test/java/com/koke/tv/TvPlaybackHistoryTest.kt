package com.koke.tv

import org.junit.Assert.*
import org.junit.Test
import org.json.JSONArray
import org.json.JSONObject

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
        assertEquals(180_000, TvPlaybackHistory("session", file) { 1234 }
            .snapshot().second.single().durationMs)
    }

    @Test fun failedDurationWriteDoesNotChangeHistory() {
        val file = MemoryFile()
        val history = TvPlaybackHistory("session", file) { 1234 }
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
            "phone", "Phone", 1234, "Singer"), state, 0, 12345)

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
        assertEquals(2, TvPlaybackHistory("session", file) { 1234 }.snapshot().second.size)
    }

    @Test fun historyIsBoundedSessionScopedAndFailedWriteDoesNotAdvance() {
        val file = MemoryFile()
        val history = TvPlaybackHistory("session", file) { 1234 }
        file.fail = true
        assertNull(history.record(playing(0)))
        assertEquals(0, history.snapshot().first)
        file.fail = false
        (0..60).forEach { assertNotNull(history.record(playing(it))) }
        assertEquals(50, history.snapshot().second.size)
        assertEquals("play-60", history.snapshot().second.first().playbackId)
        assertEquals("play-11", history.snapshot().second.last().playbackId)
        assertThrows(IllegalArgumentException::class.java) {
            TvPlaybackHistory("other-session", file) { 1234 }
        }
    }

    @Test fun legacyHistoryDropsUntimedYouTubeDetailsButKeepsPlayTimestamp() {
        val file = MemoryFile()
        file.bytes = JSONObject().put("schema", 1).put("session_id", "session")
            .put("revision", 1).put("entries", JSONArray().put(JSONObject()
                .put("playback_id", "played-1").put("video_id", "ki6GPleDNPg")
                .put("title", "Legacy title").put("artist", "Legacy artist")
                .put("channel", "Legacy channel").put("played_at_ms", 777)
                .put("duration_ms", 123))).toString().toByteArray()
        val history = TvPlaybackHistory("session", file) { 1000 }
        val item = history.snapshot().second.single()
        assertEquals("played-1", item.playbackId)
        assertEquals(777, item.playedAtMs)
        assertEquals("", item.videoId)
        assertEquals("", item.title)
        assertTrue(history.maintainMetadata())
        assertFalse(String(file.bytes!!).contains("ki6GPleDNPg"))
        assertFalse(String(file.bytes!!).contains("Legacy title"))
    }

    @Test fun legacyHistoryCanRefreshInOneMetadataBatch() {
        val file = MemoryFile()
        file.bytes = JSONObject().put("schema", 1).put("session_id", "session")
            .put("revision", 1).put("entries", JSONArray().put(JSONObject()
                .put("playback_id", "played-1").put("video_id", "ki6GPleDNPg")
                .put("title", "Unverified old title").put("artist", "Old artist")
                .put("channel", "Old channel").put("played_at_ms", 777)
                .put("duration_ms", 123))).toString().toByteArray()
        var batches = 0
        val verifier = object : TvAvailabilityVerifier {
            override fun check(videoId: String) = null
            override fun metadataBatch(videoIds: List<String>): Map<String, TvEligibleVideo> {
                batches++
                assertEquals(listOf("ki6GPleDNPg"), videoIds)
                return mapOf("ki6GPleDNPg" to TvEligibleVideo("ki6GPleDNPg",
                    "Fresh Karaoke", "", "Fresh Channel"))
            }
        }
        val history = TvPlaybackHistory("session", file, verifier) { 1000 }
        assertEquals("", history.snapshot().second.single().videoId)
        assertTrue(history.maintainMetadata())
        assertEquals(1, batches)
        val item = history.snapshot().second.single()
        assertEquals("Fresh Karaoke", item.title)
        assertEquals(777, item.playedAtMs)
        assertEquals(1000, item.metadataFetchedAtMs)
        assertFalse(String(file.bytes!!).contains("Unverified old title"))
    }

    @Test fun activeHistoryScrubsMetadataAfterThirtyDays() {
        val file = MemoryFile()
        var clock = 1234L
        val history = TvPlaybackHistory("session", file) { clock }
        assertNotNull(history.record(playing(1)))
        clock += 31L * 24 * 60 * 60 * 1000
        assertTrue(history.maintainMetadata())
        assertEquals("", history.snapshot().second.single().videoId)
        assertEquals(1234, history.snapshot().second.single().playedAtMs)
        assertFalse(String(file.bytes!!).contains("ki6GPleDNPg"))
    }
}
