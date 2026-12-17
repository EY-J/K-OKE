package com.koke.tv

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

class TvSharedQueueTest {
    @Test fun productionAddRequiresTvVerifiedMetadataAndIgnoresPhoneDescription() {
        val queue = TvSharedQueue("shared-session", MemoryFile(), openKaraoke = true,
            requireIndependentVerification = true)
        val forged = JSONObject().put("video_id", "ki6GPleDNPg")
            .put("title", "Forged Karaoke").put("channel", "Forged Channel")
        assertEquals("video_not_eligible_on_tv", queue.mutate(V2MessageType.QUEUE_ADD,
            "add-1", "shared-session", "phone-a", 1, 0, forged, "AJ").reason)
        assertTrue(queue.mutate(V2MessageType.QUEUE_ADD, "add-1", "shared-session",
            "phone-a", 1, 0, forged, "AJ",
            TvEligibleVideo("ki6GPleDNPg", "Actual Song Karaoke", "", "Verified Channel")).accepted)
        assertEquals("Actual Song Karaoke", queue.snapshot().entries.single().title)
        assertEquals("Verified Channel", queue.snapshot().entries.single().channel)
        assertEquals("duplicate_or_stale_command", queue.mutate(V2MessageType.QUEUE_ADD,
            "add-1", "shared-session", "phone-a", 1, 1, forged, "AJ",
            TvEligibleVideo("ki6GPleDNPg", "Actual Song Karaoke", "", "Verified Channel")).reason)
    }

    @Test fun queueEditsContinueAfter4096CommandsWithDurableReplayProtection() {
        val file = MemoryFile()
        var queue = TvSharedQueue("shared-session", file, openKaraoke = true)
        val video = JSONObject().put("video_id", "ki6GPleDNPg")
            .put("title", "Fixture Karaoke").put("channel", "Karaoke Channel")
        for (sequence in 1L..4100L) {
            val payload = if (sequence % 2L == 1L) video else
                JSONObject().put("queue_entry_id", queue.snapshot().entries.single().id)
            val type = if (sequence % 2L == 1L) V2MessageType.QUEUE_ADD else V2MessageType.QUEUE_REMOVE
            assertTrue("command $sequence", queue.mutate(type, "cmd-$sequence",
                "shared-session", "phone-a", sequence, sequence - 1, payload).accepted)
        }
        assertTrue(JSONObject(String(file.bytes!!)).getJSONArray("commands").length() <= 256)
        queue = TvSharedQueue("shared-session", file, openKaraoke = true)
        assertEquals("duplicate_or_stale_command", queue.mutate(V2MessageType.QUEUE_ADD,
            "cmd-1", "shared-session", "phone-a", 1, 4100, video).reason)
        assertTrue(queue.mutate(V2MessageType.QUEUE_ADD, "cmd-4101", "shared-session",
            "phone-a", 4101, 4100, video).accepted)
        assertTrue(queue.mutate(V2MessageType.QUEUE_ADD, "other-1", "shared-session",
            "phone-b", 1, 4101, video).accepted)
        val reversed = queue.snapshot().entries.map { it.id }.reversed()
        assertTrue(queue.mutate(V2MessageType.QUEUE_REORDER, "other-2", "shared-session",
            "phone-b", 2, 4102, JSONObject().put("queue_entry_ids", JSONArray(reversed))).accepted)
        assertEquals(reversed, queue.snapshot().entries.map { it.id })
        assertTrue(queue.mutate(V2MessageType.QUEUE_REMOVE, "cmd-4102", "shared-session",
            "phone-a", 4102, 4103,
            JSONObject().put("queue_entry_id", queue.snapshot().entries
                .first { it.addedById == "phone-a" }.id)).accepted)
        assertEquals(1, queue.snapshot().entries.size)
        assertEquals("duplicate_or_stale_command", TvSharedQueue("shared-session", file,
            openKaraoke = true).mutate(V2MessageType.QUEUE_ADD, "cmd-1",
            "shared-session", "phone-a", 1, 4104, video).reason)
    }
    @Test fun repeatedVideoEntriesRemainDistinctAcrossReorderRemoveAndRestore() {
        val file = MemoryFile()
        var queue = TvSharedQueue("shared-session", file, openKaraoke = true)
        fun add(sequence: Long, expectedRevision: Long) = queue.mutate(
            V2MessageType.QUEUE_ADD, "repeat-$sequence", "shared-session", "phone-a",
            sequence, expectedRevision, JSONObject().put("video_id", "ki6GPleDNPg")
                .put("title", "Repeated Karaoke").put("channel", "Karaoke Channel"))
        assertTrue(add(1, 0).accepted)
        assertTrue(add(2, 1).accepted)
        assertTrue(add(3, 2).accepted)
        val ids = queue.snapshot().entries.map { it.id }
        assertEquals(3, ids.toSet().size)
        assertEquals(3, queue.snapshot().entries.count { it.videoId == "ki6GPleDNPg" })
        assertTrue(queue.mutate(V2MessageType.QUEUE_REORDER, "reorder", "shared-session",
            "phone-b", 1, 3, JSONObject().put("queue_entry_ids",
                JSONArray(listOf(ids[2], ids[0], ids[1])))).accepted)
        queue = TvSharedQueue("shared-session", file, openKaraoke = true)
        assertEquals(listOf(ids[2], ids[0], ids[1]), queue.snapshot().entries.map { it.id })
        assertTrue(queue.mutate(V2MessageType.QUEUE_REMOVE, "remove", "shared-session",
            "phone-a", 4, 4, JSONObject().put("queue_entry_id", ids[0])).accepted)
        assertEquals(listOf(ids[2], ids[1]), queue.snapshot().entries.map { it.id })
        assertEquals(2, TvSharedQueue("shared-session", file, openKaraoke = true)
            .snapshot().entries.count { it.videoId == "ki6GPleDNPg" })
    }

    @Test fun repeatedVideoCanBeQueuedWhileCurrentAndAdvancesWithNewPlaybackIdentity() {
        val file = MemoryFile()
        val queue = TvSharedQueue("shared-session", file, openKaraoke = true)
        fun add(sequence: Long, expectedRevision: Long) = queue.mutate(
            V2MessageType.QUEUE_ADD, "repeat-$sequence", "shared-session", "phone-a",
            sequence, expectedRevision, JSONObject().put("video_id", "ki6GPleDNPg")
                .put("title", "Repeated Karaoke").put("channel", "Karaoke Channel"))
        assertTrue(add(1, 0).accepted)
        assertTrue(add(2, 1).accepted)
        val playback = TvSharedPlayback(queue)
        val first = playback.command(V2MessageType.PLAY, "play", "phone-b", 1, 0, JSONObject())
        assertTrue(first.accepted)
        assertEquals(1, queue.snapshot().entries.size)
        assertTrue(add(3, 3).accepted) // The video is already current and upcoming.
        val firstId = first.snapshot.playbackId!!
        assertTrue(playback.observe(firstId, "playing", 100, 1_000))
        assertTrue(playback.completeFromPlayer(firstId))
        val second = playback.snapshot()
        assertEquals("ki6GPleDNPg", second.current!!.videoId)
        assertNotEquals(first.snapshot.current!!.id, second.current.id)
        assertNotEquals(firstId, second.playbackId)
        assertEquals(1, queue.snapshot().entries.size)
        assertFalse(playback.completeFromPlayer(firstId))
        assertEquals(1, queue.snapshot().entries.size)
        val restored = TvSharedQueue("shared-session", file, openKaraoke = true)
        assertEquals(second.current.id, restored.playbackRecord().current?.id)
        assertEquals("ki6GPleDNPg", restored.snapshot().entries.single().videoId)
        assertTrue(playback.observe(second.playbackId!!, "playing", 100, 1_000))
        assertTrue(playback.completeFromPlayer(second.playbackId!!))
        assertEquals("ki6GPleDNPg", playback.snapshot().current!!.videoId)
        assertTrue(queue.snapshot().entries.isEmpty())
    }
    @Test fun queueAddAfterPlaybackPreservesDurableCurrentRevisionAndHistory() {
        val file = MemoryFile()
        val queue = TvSharedQueue("shared-session", file, openKaraoke = true)
        fun add(video: String, revision: Long, sequence: Long) = queue.mutate(
            V2MessageType.QUEUE_ADD, "add-$sequence", "shared-session", "phone-b",
            sequence, revision, JSONObject().put("video_id", video)
                .put("title", "Fixture Karaoke $sequence").put("channel", "Karaoke Channel"))
        assertTrue(add("ki6GPleDNPg", 0, 1).accepted)
        assertTrue(add("aS2mCY0o12k", 1, 2).accepted)
        val playback = TvSharedPlayback(queue)
        val started = playback.command(V2MessageType.PLAY, "play-first", "phone-a", 1, 0, JSONObject())
        assertTrue(started.accepted)
        val firstId = started.snapshot.playbackId!!
        assertEquals(1, queue.playbackRecord().revision)
        assertTrue(add("gKQSNuRQZJ0", 3, 3).accepted)
        assertEquals(1, queue.playbackRecord().revision)
        assertEquals(firstId, queue.playbackRecord().playbackId)
        assertEquals("ki6GPleDNPg", queue.playbackRecord().current!!.videoId)
        assertTrue("phone-a:play-first" in queue.playbackHistory().second)

        val restoredQueue = TvSharedQueue("shared-session", file, openKaraoke = true)
        val restoredPlayback = TvSharedPlayback(restoredQueue)
        assertEquals("interrupted", restoredPlayback.snapshot().status)
        assertEquals(firstId, restoredPlayback.snapshot().playbackId)
        assertEquals(1, restoredPlayback.snapshot().revision)
        val resumed = restoredPlayback.command(V2MessageType.PLAY, "resume-first", "phone-a", 2,
            1, JSONObject().put("target_playback_id", firstId))
        assertTrue(resumed.accepted)
        assertEquals(2, resumed.snapshot.revision)
        assertTrue(restoredPlayback.observe(firstId, "playing", 100, 1_000))
        assertTrue(restoredPlayback.completeFromPlayer(firstId))
        assertEquals("aS2mCY0o12k", restoredPlayback.snapshot().current!!.videoId)
        assertEquals(listOf("gKQSNuRQZJ0"), restoredQueue.snapshot().entries.map { it.videoId })
        assertFalse(restoredPlayback.completeFromPlayer(firstId))
        val revisionAfterEnd = restoredQueue.snapshot().revision
        assertTrue(restoredQueue.mutate(V2MessageType.QUEUE_ADD, "add-after-ended",
            "shared-session", "phone-b", 4, revisionAfterEnd,
            JSONObject().put("video_id", "M7lc1UVf-VE")
                .put("title", "Another Fixture Karaoke").put("channel", "Karaoke Channel")).accepted)
        assertEquals(3, restoredQueue.playbackRecord().revision)
        assertEquals("aS2mCY0o12k", restoredQueue.playbackRecord().current!!.videoId)
        val secondId = restoredPlayback.snapshot().playbackId!!
        assertTrue(restoredPlayback.observe(secondId, "playing", 50, 1_000))
        assertTrue(restoredPlayback.command(V2MessageType.PAUSE, "pause-after-add", "phone-a",
            3, 3, JSONObject().put("target_playback_id", secondId)).accepted)
        assertEquals(4, restoredQueue.playbackRecord().revision)
    }

    @Test fun openKaraokeResultMovesToCurrentWithoutReviewOrDuplicateDequeue() {
        val file = MemoryFile()
        val q = TvSharedQueue("shared-session", file, openKaraoke = true)
        val first = q.mutate(V2MessageType.QUEUE_ADD, "add-open", "shared-session", "phone-a", 1, 0,
            JSONObject().put("video_id", "ki6GPleDNPg")
                .put("title", "Sample Karaoke").put("channel", "Karaoke Channel"))
        assertTrue(first.accepted)
        val second = q.mutate(V2MessageType.QUEUE_ADD, "add-next", "shared-session", "phone-b", 1, 1,
            JSONObject().put("video_id", "aS2mCY0o12k")
                .put("title", "Next Minus One").put("channel", "Backing Channel"))
        assertTrue(second.accepted)
        val playback = TvSharedPlayback(q)
        val played = playback.command(V2MessageType.PLAY, "play-open", "phone-a", 1, 0, JSONObject())
        assertTrue(played.accepted)
        assertEquals("ki6GPleDNPg", played.snapshot.current!!.videoId)
        assertEquals("loading", played.snapshot.status)
        assertEquals(3, q.snapshot().revision)
        assertEquals(listOf("aS2mCY0o12k"), q.snapshot().entries.map { it.videoId })
        assertEquals("duplicate_or_stale_command", playback.command(V2MessageType.PLAY,
            "play-open", "phone-a", 1, 1, JSONObject()).reason)
        val restored = TvSharedQueue("shared-session", file, openKaraoke = true)
        assertEquals("ki6GPleDNPg", restored.playbackRecord().current!!.videoId)
        assertEquals(1, restored.snapshot().entries.size)
        val next = playback.command(V2MessageType.NEXT, "next-open", "phone-b", 1, 1,
            JSONObject().put("target_playback_id", played.snapshot.playbackId))
        assertTrue(next.accepted)
        assertEquals("aS2mCY0o12k", next.snapshot.current!!.videoId)
        assertTrue(q.snapshot().entries.isEmpty())
    }

    @Test fun openKaraokeRejectsNonKaraokeMetadataAndRevokedVideo() {
        val q = TvSharedQueue("shared-session", MemoryFile(), openKaraoke = true,
            isRevoked = { it == "ki6GPleDNPg" })
        fun add(id: String, title: String, channel: String) = q.mutate(V2MessageType.QUEUE_ADD,
            "add-$id", "shared-session", "phone-a", 1, 0,
            JSONObject().put("video_id", id).put("title", title).put("channel", channel))
        assertEquals("video_not_eligible_on_tv", add("ki6GPleDNPg", "Sample Karaoke", "Channel").reason)
        assertEquals("video_not_eligible_on_tv", add("aS2mCY0o12k", "Official Music Video", "Artist").reason)
        assertEquals(0, q.snapshot().revision)
    }
    private class MemoryFile : TvQueuePersistence {
        var bytes: ByteArray? = null
        var fail = false
        override fun read() = bytes?.copyOf()
        override fun write(bytes: ByteArray) {
            if (fail) throw IllegalStateException("storage unavailable")
            this.bytes = bytes.copyOf()
        }
    }

    private val eligible = TvKaraokeEligibility { id ->
        if (id in setOf("ki6GPleDNPg", "aS2mCY0o12k", "gKQSNuRQZJ0"))
            TvEligibleVideo(id, "Reviewed $id", "Artist", "Karaoke channel") else null
    }

    private fun queue(file: MemoryFile, gate: TvKaraokeEligibility = eligible) =
        TvSharedQueue("shared-session", file, gate) { 1_700_000_000_000L }

    private fun add(q: TvSharedQueue, video: String, participant: String, seq: Long,
                    revision: Long, command: String) = q.mutate(V2MessageType.QUEUE_ADD, command,
        "shared-session", participant, seq, revision, JSONObject().put("video_id", video)
            .put("approved", true).put("title", "untrusted title"))

    @Test fun twoParticipantsConvergeWithRevisionAndIgnoreClientApproval() {
        val file = MemoryFile()
        val q = queue(file)
        val a = add(q, "ki6GPleDNPg", "phone-a", 1, 0, "cmd-a")
        assertTrue(a.accepted)
        assertEquals("Reviewed ki6GPleDNPg", a.snapshot.entries.single().title)
        val stale = add(q, "aS2mCY0o12k", "phone-b", 1, 0, "cmd-b")
        assertFalse(stale.accepted)
        assertEquals("stale_revision", stale.reason)
        val b = add(q, "aS2mCY0o12k", "phone-b", 2, 1, "cmd-b-retry")
        assertTrue(b.accepted)
        assertEquals(2, b.snapshot.revision)
        assertEquals(listOf("phone-a", "phone-b"), b.snapshot.entries.map { it.addedById })
        assertEquals(listOf(0, 1), (0 until b.snapshot.toJson().getJSONArray("upcoming").length())
            .map { b.snapshot.toJson().getJSONArray("upcoming").getJSONObject(it).getInt("position") })
    }

    @Test fun onlyRequestingParticipantCanRemoveUpcomingEntry() {
        val q = queue(MemoryFile())
        assertTrue(add(q, "ki6GPleDNPg", "phone-a", 1, 0, "add-a").accepted)
        val id = q.snapshot().entries.single().id
        val denied = q.mutate(V2MessageType.QUEUE_REMOVE, "remove-b",
            "shared-session", "phone-b", 1, 1,
            JSONObject().put("queue_entry_id", id))
        assertEquals("not_request_owner", denied.reason)
        assertEquals(1, q.snapshot().revision)
        assertEquals(id, q.snapshot().entries.single().id)
        assertTrue(q.mutate(V2MessageType.QUEUE_REMOVE, "remove-a",
            "shared-session", "phone-a", 2, 1,
            JSONObject().put("queue_entry_id", id)).accepted)
        assertTrue(q.snapshot().entries.isEmpty())
    }

    @Test fun authenticatedRequesterAlsoSuppliesSingerAndSurvivesStorageReload() {
        val file = MemoryFile()
        val q = queue(file)
        val first = q.mutate(V2MessageType.QUEUE_ADD, "song-a", "shared-session",
            "phone-a", 1, 0, JSONObject().put("video_id", "ki6GPleDNPg")
                .put("singer_name", "  Jamie  "), "Alex")
        assertTrue(first.accepted)
        val second = q.mutate(V2MessageType.QUEUE_ADD, "song-b", "shared-session",
            "phone-b", 1, 1, JSONObject().put("video_id", "aS2mCY0o12k")
                .put("singer_name", "Fabricated"), "Sam")
        assertTrue(second.accepted)
        val ids = second.snapshot.entries.map { it.id }.reversed()
        assertTrue(q.mutate(V2MessageType.QUEUE_REORDER, "move", "shared-session",
            "phone-b", 2, 2, JSONObject().put("queue_entry_ids", JSONArray(ids))).accepted)
        val restored = queue(file).snapshot().entries
        assertEquals(ids, restored.map { it.id })
        assertEquals("Alex", restored[1].singerName)
        assertEquals("Alex", restored[1].addedByName)
        assertEquals("phone-a", restored[1].addedById)
        assertEquals("Sam", restored[0].singerName)
        val fabricated = q.mutate(V2MessageType.QUEUE_ADD,
            "bad-singer", "shared-session", "phone-a", 2, 3,
            JSONObject().put("video_id", "ki6GPleDNPg")
                .put("singer_name", "x".repeat(21)), "Alex")
        assertTrue(fabricated.accepted)
        assertEquals("Alex", fabricated.snapshot.entries.last().singerName)
    }

    @Test fun concurrentAddsSerializeAndRetryAgainstNewRevision() {
        val q = queue(MemoryFile())
        val start = CountDownLatch(1)
        val done = CountDownLatch(2)
        val results = arrayOfNulls<TvQueueResult>(2)
        listOf("ki6GPleDNPg", "aS2mCY0o12k").forEachIndexed { index, id ->
            thread {
                start.await()
                results[index] = add(q, id, "phone-$index", 1, 0, "cmd-$index")
                done.countDown()
            }
        }
        start.countDown()
        assertTrue(done.await(5, TimeUnit.SECONDS))
        assertEquals(1, results.count { it!!.accepted })
        assertEquals(1, q.snapshot().entries.size)
        val loser = results.indexOfFirst { !it!!.accepted }
        assertEquals("stale_revision", results[loser]!!.reason)
        assertTrue(add(q, listOf("ki6GPleDNPg", "aS2mCY0o12k")[loser],
            "phone-$loser", 2, 1, "retry-$loser").accepted)
        assertEquals(2, q.snapshot().entries.size)
        assertEquals(2, q.snapshot().revision)
    }

    @Test fun duplicateUnauthorizedAndUnverifiedAddsFail() {
        val q = queue(MemoryFile())
        assertEquals("video_not_eligible_on_tv", add(q, "M7lc1UVf-VE", "phone-a", 1, 0, "bad").reason)
        assertEquals("invalid_command", q.mutate(V2MessageType.QUEUE_CLEAR, "x", "wrong-session",
            "phone-a", 1, 0, JSONObject()).reason)
        assertEquals("invalid_command", q.mutate(V2MessageType.QUEUE_CLEAR, "x", "shared-session",
            "", 1, 0, JSONObject()).reason)
        assertTrue(add(q, "ki6GPleDNPg", "phone-a", 2, 0, "accepted").accepted)
        assertEquals("duplicate_or_stale_command",
            add(q, "aS2mCY0o12k", "phone-a", 2, 1, "accepted").reason)
        assertEquals(1, q.snapshot().entries.size)
        val deniedProduction = queue(MemoryFile(), TvKaraokeEligibility { null })
        assertEquals("video_not_eligible_on_tv",
            add(deniedProduction, "ki6GPleDNPg", "phone-a", 1, 0, "closed").reason)
    }

    @Test fun removeReorderClearAndStoreRecreationPreserveCommittedState() {
        val file = MemoryFile()
        var q = queue(file)
        assertTrue(add(q, "ki6GPleDNPg", "a", 1, 0, "a1").accepted)
        assertTrue(add(q, "aS2mCY0o12k", "b", 1, 1, "b1").accepted)
        assertTrue(add(q, "gKQSNuRQZJ0", "a", 2, 2, "a2").accepted)
        val ids = q.snapshot().entries.map { it.id }
        val reorder = q.mutate(V2MessageType.QUEUE_REORDER, "b2", "shared-session", "b", 2, 3,
            JSONObject().put("queue_entry_ids", JSONArray(listOf(ids[2], ids[0], ids[1]))))
        assertTrue(reorder.accepted)
        assertEquals(listOf(ids[2], ids[0], ids[1]), q.snapshot().entries.map { it.id })
        q = queue(file) // New state-machine instance reads the committed atomic snapshot.
        assertEquals(4, q.snapshot().revision)
        assertEquals(listOf(ids[2], ids[0], ids[1]), q.snapshot().entries.map { it.id })
        assertEquals("duplicate_or_stale_command", add(q, "ki6GPleDNPg", "a", 1, 4, "a1").reason)
        assertTrue(q.mutate(V2MessageType.QUEUE_REMOVE, "a3", "shared-session", "a", 3, 4,
            JSONObject().put("queue_entry_id", ids[0])).accepted)
        assertEquals(2, q.snapshot().entries.size)
        assertTrue(q.mutate(V2MessageType.QUEUE_CLEAR, "b3", "shared-session", "b", 3, 5,
            JSONObject()).accepted)
        assertEquals(0, queue(file).snapshot().entries.size)
        assertEquals(6, queue(file).snapshot().revision)
    }

    @Test fun failedAtomicWriteDoesNotChangeRevisionOrEntries() {
        val file = MemoryFile()
        val q = queue(file)
        file.fail = true
        val result = add(q, "ki6GPleDNPg", "a", 1, 0, "a1")
        assertEquals("queue_storage_error", result.reason)
        assertEquals(0, q.snapshot().revision)
        assertTrue(q.snapshot().entries.isEmpty())
        file.fail = false
        assertTrue(add(q, "ki6GPleDNPg", "a", 1, 0, "a1").accepted)
    }

    @Test fun existingQueueSchemaLoadsAndMigratesWithoutLosingUpcoming() {
        val file = MemoryFile()
        val q = queue(file)
        assertTrue(add(q, "ki6GPleDNPg", "a", 1, 0, "a1").accepted)
        val older = JSONObject(String(file.bytes!!, Charsets.UTF_8)).put("schema", 1)
        older.remove("playback")
        older.remove("playback_high_water")
        older.remove("playback_commands")
        file.bytes = older.toString().toByteArray(Charsets.UTF_8)
        val restored = queue(file)
        assertEquals(1, restored.snapshot().revision)
        assertEquals("ki6GPleDNPg", restored.snapshot().entries.single().videoId)
        assertEquals(0, restored.playbackRecord().revision)
        assertTrue(add(restored, "aS2mCY0o12k", "b", 1, 1, "b1").accepted)
        assertEquals(2, queue(file).snapshot().entries.size)
        assertEquals(2, JSONObject(String(file.bytes!!, Charsets.UTF_8)).getInt("schema"))
    }

    @Test fun expiredQueueMetadataIsScrubbedWithoutLosingRequestIdentity() {
        val file = MemoryFile()
        var clock = 1_700_000_000_000L
        val queue = TvSharedQueue("shared-session", file, openKaraoke = true,
            requireIndependentVerification = true, now = { clock })
        val result = queue.mutate(V2MessageType.QUEUE_ADD, "add", "shared-session",
            "phone", 1, 0, JSONObject().put("video_id", "ki6GPleDNPg"),
            verifiedVideo = TvEligibleVideo("ki6GPleDNPg", "Song Karaoke", "", "Channel"))
        assertTrue(result.accepted)
        val requestId = queue.snapshot().entries.single().id
        clock += 31L * 24 * 60 * 60 * 1000
        assertFalse(queue.isEligible("ki6GPleDNPg"))
        assertTrue(queue.maintainMetadata())
        val item = queue.snapshot().entries.single()
        assertEquals(requestId, item.id)
        assertEquals("", item.videoId)
        assertEquals("Unavailable video", item.title)
        assertFalse(String(file.bytes!!).contains("ki6GPleDNPg"))
    }
}
