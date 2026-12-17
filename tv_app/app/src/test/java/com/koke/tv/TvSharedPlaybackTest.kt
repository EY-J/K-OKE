package com.koke.tv

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

class TvSharedPlaybackTest {
    private class MemoryFile : TvQueuePersistence {
        var bytes: ByteArray? = null
        var fail = false
        var writes = 0
        override fun read() = bytes?.copyOf()
        override fun write(bytes: ByteArray) {
            if (fail) throw IllegalStateException("storage unavailable")
            this.bytes = bytes.copyOf()
            writes++
        }
    }
    private fun seededQueue(file: MemoryFile = MemoryFile(), session: String = "session"): TvSharedQueue {
        val eligible = TvKaraokeEligibility { id -> TvEligibleVideo(id, "Karaoke $id", "Artist", "Channel") }
        val queue = TvSharedQueue(session, file, eligible)
        listOf("ki6GPleDNPg", "aS2mCY0o12k", "gKQSNuRQZJ0").forEachIndexed { index, id ->
            assertTrue(queue.mutate(V2MessageType.QUEUE_ADD, "seed-$index", session, "test-phone",
                index.toLong() + 1, index.toLong(), JSONObject().put("video_id", id)).accepted)
        }
        return queue
    }
    private fun control(playback: TvSharedPlayback, type: V2MessageType, participant: String,
                        seq: Long, revision: Long, id: String, payload: JSONObject = JSONObject()) =
        playback.command(type, id, participant, seq, revision, payload)

    @Test fun tvLocalRetryAndSkipUseExistingDurableTransitionOnlyOnce() {
        val queue = seededQueue()
        val actions = mutableListOf<String>()
        val playback = TvSharedPlayback(queue, TvPlaybackDriver { action, _, _, _ -> actions += action })
        val started = control(playback, V2MessageType.PLAY, "phone", 1, 0, "start")
        val firstId = started.snapshot.playbackId!!
        val firstSong = started.snapshot.current!!
        assertTrue(playback.observe(firstId, "error", 0, 0))
        val queueBeforeRetry = queue.snapshot()
        val retried = playback.recoverFailedCurrent(V2MessageType.PLAY, firstId, 1)
        assertTrue(retried.accepted)
        assertEquals("loading", retried.snapshot.status)
        assertEquals(firstSong, retried.snapshot.current)
        assertEquals(firstId, retried.snapshot.playbackId)
        assertEquals(queueBeforeRetry, queue.snapshot())
        assertFalse(playback.recoverFailedCurrent(V2MessageType.PLAY, firstId, 1).accepted)
        assertTrue(playback.observe(firstId, "error", 0, 0))
        val skipped = playback.recoverFailedCurrent(V2MessageType.NEXT, firstId, 2)
        assertTrue(skipped.accepted)
        assertEquals("loading", skipped.snapshot.status)
        assertNotEquals(firstId, skipped.snapshot.playbackId)
        assertEquals(1, queue.snapshot().entries.size)
        assertFalse(playback.recoverFailedCurrent(V2MessageType.NEXT, firstId, 2).accepted)
        assertEquals(listOf("load", "load", "load"), actions)
    }

    @Test fun tvLocalSkipWithNoUpcomingReturnsToIdleWithoutEndingSession() {
        val queue = seededQueue()
        val playback = TvSharedPlayback(queue)
        val started = control(playback, V2MessageType.PLAY, "phone", 1, 0, "start")
        val id = started.snapshot.playbackId!!
        // Keep the current song; remove only the upcoming entries.
        assertTrue(queue.mutate(V2MessageType.QUEUE_CLEAR, "clear", "session", "phone",
            4, queue.snapshot().revision, JSONObject()).accepted)
        assertTrue(playback.observe(id, "error", 0, 0))
        val result = playback.recoverFailedCurrent(V2MessageType.NEXT, id, 1)
        assertTrue(result.accepted)
        assertEquals("idle", result.snapshot.status)
        assertNull(result.snapshot.current)
        assertNull(result.snapshot.playbackId)
        assertTrue(queue.snapshot().entries.isEmpty())
    }

    @Test fun firstAdditionAutoplaysOnceAndLaterDuplicatesRemainUpcoming() {
        val file = MemoryFile()
        val queue = TvSharedQueue("session", file,
            TvKaraokeEligibility { id -> TvEligibleVideo(id, "Karaoke $id", "Artist", "Channel") })
        val actions = mutableListOf<String>()
        val playback = TvSharedPlayback(queue, TvPlaybackDriver { action, _, _, _ -> actions += action })
        fun add(command: String, videoId: String, sequence: Long): Boolean =
            queue.mutate(V2MessageType.QUEUE_ADD, command, "session", "phone", sequence,
                queue.snapshot().revision, JSONObject().put("video_id", videoId)).accepted

        assertTrue(add("first", "ki6GPleDNPg", 1))
        val started = playback.autoplayFirstQueued()!!
        assertTrue(started.accepted)
        assertEquals("loading", started.snapshot.status)
        assertEquals("ki6GPleDNPg", started.snapshot.current!!.videoId)
        assertEquals(0, queue.snapshot().entries.size)
        assertEquals(2, queue.snapshot().revision)
        assertEquals(1, started.snapshot.revision)
        assertEquals(listOf("load"), actions)
        assertNull(playback.autoplayFirstQueued())

        assertTrue(add("duplicate", "ki6GPleDNPg", 2))
        assertTrue(add("third", "aS2mCY0o12k", 3))
        assertNull(playback.autoplayFirstQueued())
        assertEquals(listOf("load"), actions)
        assertEquals(2, queue.snapshot().entries.size)
        assertNotEquals(started.snapshot.current!!.id, queue.snapshot().entries.first().id)
        assertEquals("ki6GPleDNPg", queue.snapshot().entries.first().videoId)
        assertEquals("aS2mCY0o12k", queue.snapshot().entries.last().videoId)

        val id = started.snapshot.playbackId!!
        assertTrue(playback.observe(id, "playing", 1_000, 180_000))
        assertTrue(control(playback, V2MessageType.PAUSE, "phone", 4, 1, "pause",
            JSONObject().put("target_playback_id", id)).accepted)
        assertTrue(playback.observe(id, "paused", 1_000, 180_000))
        assertNull(playback.autoplayFirstQueued())
        assertEquals("paused", playback.snapshot().status)
        assertEquals(2, queue.snapshot().entries.size)
    }

    @Test fun existingUpcomingStartsFirstAndFailedCommitCanBeRetried() {
        val file = MemoryFile()
        val queue = seededQueue(file)
        val actions = mutableListOf<String>()
        val playback = TvSharedPlayback(queue, TvPlaybackDriver { action, _, _, _ -> actions += action })
        file.fail = true
        val failed = playback.autoplayFirstQueued()!!
        assertFalse(failed.accepted)
        assertEquals("queue_storage_error", failed.reason)
        assertEquals(3, queue.snapshot().entries.size)
        assertNull(playback.snapshot().current)
        assertTrue(actions.isEmpty())
        file.fail = false
        val started = playback.autoplayFirstQueued()!!
        assertTrue(started.accepted)
        assertEquals("ki6GPleDNPg", started.snapshot.current!!.videoId)
        assertEquals(2, queue.snapshot().entries.size)
        assertEquals(listOf("load"), actions)
    }

    @Test fun concurrentAutoplayRequestsDispatchOnlyOneLoadAndFailureIsNotPlaying() {
        val queue = seededQueue()
        val actions = mutableListOf<String>()
        val playback = TvSharedPlayback(queue, TvPlaybackDriver { action, _, _, _ -> actions += action })
        val start = CountDownLatch(1)
        val done = CountDownLatch(2)
        val results = arrayOfNulls<TvPlaybackResult>(2)
        (0..1).forEach { index -> thread {
            start.await()
            results[index] = playback.autoplayFirstQueued()
            done.countDown()
        } }
        start.countDown()
        assertTrue(done.await(5, TimeUnit.SECONDS))
        assertEquals(1, results.count { it?.accepted == true })
        assertEquals(listOf("load"), actions)
        assertEquals("loading", playback.snapshot().status)

        val errorQueue = seededQueue()
        val failing = TvSharedPlayback(errorQueue, TvPlaybackDriver { _, _, _, _ ->
            throw IllegalStateException("player not ready")
        })
        val attempted = failing.autoplayFirstQueued()!!
        assertTrue(attempted.accepted) // The durable handoff succeeded.
        assertEquals("playback_driver_error", attempted.reason)
        assertEquals("error", failing.snapshot().status)
        assertEquals(2, errorQueue.snapshot().entries.size)
    }
    @Test fun explicitPlayPauseSeekReplayAndStopUseTvState() {
        val queue = seededQueue()
        val actions = mutableListOf<String>()
        val playback = TvSharedPlayback(queue, TvPlaybackDriver { action, _, _, _ -> actions += action })
        val start = control(playback, V2MessageType.PLAY, "a", 1, 0, "a1")
        assertTrue(start.accepted)
        assertEquals("loading", start.snapshot.status)
        assertEquals(2, queue.snapshot().entries.size)
        val currentId = start.snapshot.playbackId!!
        assertTrue(playback.observe(currentId, "playing", 20_000, 180_000))
        val target = JSONObject().put("target_playback_id", currentId)
        assertTrue(control(playback, V2MessageType.PAUSE, "b", 1, 1, "b1", target).accepted)
        assertEquals("requested_pause", playback.snapshot().status)
        assertTrue(playback.observe(currentId, "paused", 20_000, 180_000))
        assertTrue(control(playback, V2MessageType.PLAY, "a", 2, 2, "a2", target).accepted)
        assertTrue(playback.observe(currentId, "playing", 20_000, 180_000))
        assertTrue(control(playback, V2MessageType.SEEK, "b", 2, 3, "b2",
            JSONObject(target.toString()).put("delta_ms", 10_000)).accepted)
        assertEquals(30_000, playback.snapshot().positionMs)
        assertTrue(control(playback, V2MessageType.SEEK, "a", 3, 4, "a3",
            JSONObject(target.toString()).put("delta_ms", -10_000)).accepted)
        assertEquals(20_000, playback.snapshot().positionMs)
        assertTrue(control(playback, V2MessageType.REPLAY, "b", 3, 5, "b3", target).accepted)
        assertEquals(0, playback.snapshot().positionMs)
        assertTrue(control(playback, V2MessageType.STOP, "a", 4, 6, "a4",
            JSONObject().put("target_playback_id", playback.snapshot().playbackId)).accepted)
        assertEquals("idle", playback.snapshot().status)
        assertEquals(2, queue.snapshot().entries.size) // Stop retains upcoming songs.
        assertEquals(listOf("load", "pause", "play", "seek", "seek", "load", "stop"), actions)
    }

    @Test fun twoPhonesUseFreshRevisionForSequentialPlayPauseSeekNext() {
        val queue = seededQueue()
        val playback = TvSharedPlayback(queue)
        val play = control(playback, V2MessageType.PLAY, "phone-1", 1, 0, "play")
        assertTrue(play.accepted)
        val target = JSONObject().put("target_playback_id", play.snapshot.playbackId)
        assertTrue(playback.observe(play.snapshot.playbackId!!, "playing", 10_000, 180_000))
        val pause = control(playback, V2MessageType.PAUSE, "phone-2", 1,
            play.snapshot.revision, "pause", target)
        assertTrue(pause.accepted)
        val seek = control(playback, V2MessageType.SEEK, "phone-1", 2,
            pause.snapshot.revision, "seek", JSONObject(target.toString()).put("delta_ms", 10_000))
        assertTrue(seek.accepted)
        assertEquals("stale_playback_revision", control(playback, V2MessageType.NEXT,
            "phone-2", 2, pause.snapshot.revision, "old-next", target).reason)
        val next = control(playback, V2MessageType.NEXT, "phone-2", 3,
            seek.snapshot.revision, "fresh-next", target)
        assertTrue(next.accepted)
        assertEquals("aS2mCY0o12k", next.snapshot.current!!.videoId)
        assertEquals(4, next.snapshot.revision)
    }

    @Test fun simultaneousNextAtOneRevisionCannotSkipTwoSongs() {
        val queue = seededQueue()
        val playback = TvSharedPlayback(queue)
        val first = control(playback, V2MessageType.PLAY, "a", 1, 0, "start")
        val id = first.snapshot.playbackId!!
        val start = CountDownLatch(1)
        val done = CountDownLatch(2)
        val results = arrayOfNulls<TvPlaybackResult>(2)
        listOf("a", "b").forEachIndexed { index, participant -> thread {
            start.await()
            results[index] = control(playback, V2MessageType.NEXT, participant, 2, 1,
                "next-$participant", JSONObject().put("target_playback_id", id))
            done.countDown()
        } }
        start.countDown()
        assertTrue(done.await(5, TimeUnit.SECONDS))
        assertEquals(1, results.count { it!!.accepted })
        assertEquals("stale_playback_revision", results.first { !it!!.accepted }!!.reason)
        assertEquals("aS2mCY0o12k", playback.snapshot().current!!.videoId)
        assertEquals(1, queue.snapshot().entries.size)
        assertEquals(2, playback.snapshot().revision)
    }

    @Test fun duplicateStaleTargetAndOldObservationAreRejected() {
        val playback = TvSharedPlayback(seededQueue())
        val first = control(playback, V2MessageType.PLAY, "a", 1, 0, "one")
        assertTrue(first.accepted)
        assertEquals("duplicate_or_stale_command",
            control(playback, V2MessageType.NEXT, "a", 1, 1, "one").reason)
        assertEquals("stale_playback_id", control(playback, V2MessageType.NEXT, "b", 1, 1,
            "next", JSONObject().put("target_playback_id", "wrong")).reason)
        assertFalse(playback.observe("old-playback", "playing", 500, 1000))
        assertEquals(1, playback.snapshot().revision)
    }

    @Test fun handoffAndRestartRecoverCurrentUpcomingAndRevisions() {
        val file = MemoryFile()
        val queue = seededQueue(file)
        val playback = TvSharedPlayback(queue)
        val beforeWrites = file.writes
        val started = control(playback, V2MessageType.PLAY, "a", 1, 0, "start")
        assertTrue(started.accepted)
        assertEquals(beforeWrites + 1, file.writes) // One file contains both changes.
        val current = started.snapshot.current!!
        val id = started.snapshot.playbackId!!
        assertTrue(playback.observe(id, "playing", 42_000, 180_000))
        assertEquals("ki6GPleDNPg", current.videoId)
        assertEquals(4, queue.snapshot().revision)
        assertEquals(2, queue.snapshot().entries.size)
        val restoredQueue = TvSharedQueue("session", file,
            TvKaraokeEligibility { video -> TvEligibleVideo(video, "Karaoke $video", "Artist", "Channel") })
        val restoredActions = mutableListOf<String>()
        val restored = TvSharedPlayback(restoredQueue,
            TvPlaybackDriver { action, _, _, _ -> restoredActions += action })
        assertTrue(restoredActions.isEmpty()) // Reconstruction never starts the player.
        assertEquals(current.id, restored.snapshot().current!!.id)
        assertEquals(id, restored.snapshot().playbackId)
        assertEquals(1, restored.snapshot().revision)
        assertEquals("interrupted", restored.snapshot().status)
        assertEquals(42_000, restored.snapshot().positionMs)
        assertEquals(180_000, restored.snapshot().durationMs)
        assertFalse(restored.completeFromPlayer(id)) // Restart alone cannot consume the queue.
        assertEquals(4, restoredQueue.snapshot().revision)
        assertEquals(listOf("aS2mCY0o12k", "gKQSNuRQZJ0"),
            restoredQueue.snapshot().entries.map { it.videoId })
        assertEquals("duplicate_or_stale_command",
            control(restored, V2MessageType.PLAY, "a", 1, 1, "start").reason)
        assertTrue(restoredQueue.mutate(V2MessageType.QUEUE_ADD,
            "again", "session", "other", 1, 4,
            JSONObject().put("video_id", "ki6GPleDNPg")).accepted)
        assertEquals("ki6GPleDNPg", restoredQueue.snapshot().entries.last().videoId)
        assertNotEquals(current.id, restoredQueue.snapshot().entries.last().id)
    }

    @Test fun queuedOnlyRestartRejectsStaleRevisionThenStartsFromFreshSnapshot() {
        val file = MemoryFile()
        seededQueue(file) // Three committed upcoming entries, no current song.
        val restoredQueue = TvSharedQueue("session", file,
            TvKaraokeEligibility { id -> TvEligibleVideo(id, "Karaoke $id", "Artist", "Channel") })
        val actions = mutableListOf<String>()
        val restored = TvSharedPlayback(restoredQueue,
            TvPlaybackDriver { action, _, _, _ -> actions += action })
        assertEquals(3, restoredQueue.snapshot().revision)
        assertEquals(3, restoredQueue.snapshot().entries.size)
        assertEquals(0, restored.snapshot().revision)
        assertEquals("idle", restored.snapshot().status)
        assertNull(restored.snapshot().current)
        assertEquals("stale_playback_revision",
            control(restored, V2MessageType.PLAY, "phone-a", 1, 2, "stale").reason)
        assertEquals(3, restoredQueue.snapshot().entries.size)
        val accepted = control(restored, V2MessageType.PLAY, "phone-a", 2, 0, "fresh")
        assertTrue(accepted.accepted)
        assertEquals(listOf("load"), actions)
        val afterHandoffQueue = TvSharedQueue("session", file,
            TvKaraokeEligibility { id -> TvEligibleVideo(id, "Karaoke $id", "Artist", "Channel") })
        val afterHandoff = TvSharedPlayback(afterHandoffQueue)
        assertEquals("interrupted", afterHandoff.snapshot().status)
        assertEquals(1, afterHandoff.snapshot().revision)
        assertEquals(accepted.snapshot.playbackId, afterHandoff.snapshot().playbackId)
        assertEquals("ki6GPleDNPg", afterHandoff.snapshot().current?.videoId)
        assertEquals(2, afterHandoffQueue.snapshot().entries.size)
        assertEquals(4, afterHandoffQueue.snapshot().revision)
    }

    @Test fun failedHandoffRetainsSongAndCanRetrySameCommand() {
        val file = MemoryFile()
        val queue = seededQueue(file)
        val playback = TvSharedPlayback(queue)
        file.fail = true
        val failed = control(playback, V2MessageType.PLAY, "a", 1, 0, "start")
        assertFalse(failed.accepted)
        assertEquals("queue_storage_error", failed.reason)
        assertNull(playback.snapshot().current)
        assertEquals(3, queue.snapshot().revision)
        assertEquals(3, queue.snapshot().entries.size)
        file.fail = false
        assertTrue(control(playback, V2MessageType.PLAY, "a", 1, 0, "start").accepted)
        assertEquals(2, queue.snapshot().entries.size)
    }

    @Test fun duplicateCompletionDoesNotAdvanceTwiceAcrossRestart() {
        val file = MemoryFile()
        val queue = seededQueue(file)
        val playback = TvSharedPlayback(queue)
        val first = control(playback, V2MessageType.PLAY, "a", 1, 0, "start")
        val oldId = first.snapshot.playbackId!!
        assertTrue(playback.observe(oldId, "playing", 100, 1_000))
        assertTrue(playback.completeFromPlayer(oldId))
        assertFalse(playback.completeFromPlayer(oldId))
        val restoredQueue = TvSharedQueue("session", file,
            TvKaraokeEligibility { video -> TvEligibleVideo(video, "Karaoke $video", "Artist", "Channel") })
        val restored = TvSharedPlayback(restoredQueue)
        assertFalse(restored.completeFromPlayer(oldId))
        assertEquals("aS2mCY0o12k", restored.snapshot().current!!.videoId)
        assertEquals(1, restoredQueue.snapshot().entries.size)
    }

    @Test fun naturalEndAdvancesInOrderThenReturnsIdle() {
        val queue = seededQueue()
        val actions = mutableListOf<String>()
        val playback = TvSharedPlayback(queue, TvPlaybackDriver { action, _, _, _ -> actions += action })
        val first = control(playback, V2MessageType.PLAY, "a", 1, 0, "start")
        val firstId = first.snapshot.playbackId!!
        assertTrue(playback.observe(firstId, "playing", 100, 1_000))
        assertTrue(playback.completeFromPlayer(firstId))
        assertFalse(playback.completeFromPlayer(firstId))
        val second = playback.snapshot()
        assertEquals("aS2mCY0o12k", second.current!!.videoId)
        assertEquals("loading", second.status)
        assertEquals(1, queue.snapshot().entries.size)
        assertTrue(playback.observe(second.playbackId!!, "playing", 100, 1_000))
        assertTrue(playback.completeFromPlayer(second.playbackId))
        val third = playback.snapshot()
        assertEquals("gKQSNuRQZJ0", third.current!!.videoId)
        assertTrue(queue.snapshot().entries.isEmpty())
        assertTrue(playback.observe(third.playbackId!!, "playing", 100, 1_000))
        assertTrue(playback.completeFromPlayer(third.playbackId))
        assertEquals("idle", playback.snapshot().status)
        assertNull(playback.snapshot().current)
        assertEquals(6, queue.snapshot().revision)
        assertEquals(listOf("load", "load", "load", "stop"), actions)
    }

    @Test fun manualNextAndNaturalEndCannotPromoteTwoSongsAtOneRevision() {
        fun run(nextFirst: Boolean) {
            val queue = seededQueue()
            val playback = TvSharedPlayback(queue)
            val first = control(playback, V2MessageType.PLAY, "a", 1, 0, "start")
            val firstId = first.snapshot.playbackId!!
            assertTrue(playback.observe(firstId, "playing", 100, 1_000))
            val next = {
                control(playback, V2MessageType.NEXT, "b", 1, 1, "next",
                    JSONObject().put("target_playback_id", firstId))
            }
            if (nextFirst) {
                assertTrue(next().accepted)
                assertFalse(playback.completeFromPlayer(firstId))
            } else {
                assertTrue(playback.completeFromPlayer(firstId))
                assertFalse(next().accepted)
            }
            assertEquals("aS2mCY0o12k", playback.snapshot().current!!.videoId)
            assertEquals(1, queue.snapshot().entries.size)
            assertEquals(2, playback.snapshot().revision)
        }
        run(nextFirst = true)
        run(nextFirst = false)
    }

    @Test fun replayKeepsCurrentAndUpcomingWithoutAcceptingLateEnded() {
        val queue = seededQueue()
        val playback = TvSharedPlayback(queue)
        val first = control(playback, V2MessageType.PLAY, "a", 1, 0, "start")
        val id = first.snapshot.playbackId!!
        assertTrue(playback.observe(id, "playing", 100, 1_000))
        val queueRevision = queue.snapshot().revision
        val replay = control(playback, V2MessageType.REPLAY, "a", 2, 1, "replay",
            JSONObject().put("target_playback_id", id))
        assertTrue(replay.accepted)
        assertNotEquals(id, replay.snapshot.playbackId)
        assertEquals("loading", replay.snapshot.status)
        assertEquals(queueRevision, queue.snapshot().revision)
        assertFalse(playback.completeFromPlayer(id))
        assertEquals(2, queue.snapshot().entries.size)
    }

    @Test fun permanentErrorsAdvanceOnlyOncePerPlaybackId() {
        val queue = seededQueue()
        val playback = TvSharedPlayback(queue)
        val first = control(playback, V2MessageType.PLAY, "a", 1, 0, "start")
        val firstId = first.snapshot.playbackId!!
        assertTrue(playback.observe(firstId, "error", 0, 0))
        assertTrue(playback.skipPermanentError(firstId))
        assertFalse(playback.skipPermanentError(firstId))
        assertEquals("aS2mCY0o12k", playback.snapshot().current!!.videoId)
        val secondId = playback.snapshot().playbackId!!
        assertTrue(playback.observe(secondId, "error", 0, 0))
        assertTrue(playback.skipPermanentError(secondId))
        val thirdId = playback.snapshot().playbackId!!
        assertTrue(playback.observe(thirdId, "error", 0, 0))
        assertTrue(playback.skipPermanentError(thirdId))
        assertEquals("idle", playback.snapshot().status)
        assertFalse(playback.skipPermanentError(thirdId))
        assertTrue(queue.snapshot().entries.isEmpty())
    }

    @Test fun wrongSessionCannotRestoreCurrentPlayback() {
        val file = MemoryFile()
        val queue = seededQueue(file)
        assertTrue(control(TvSharedPlayback(queue), V2MessageType.PLAY, "a", 1, 0, "start").accepted)
        try {
            TvSharedQueue("another-session", file,
                TvKaraokeEligibility { video -> TvEligibleVideo(video, "Karaoke", "Artist", "Channel") })
            fail("A different session must not read the checkpoint")
        } catch (_: IllegalArgumentException) {
            // Production persistence also uses a session-scoped file name.
        }
    }

    @Test fun playerErrorKeepsCurrentAndUpcomingAndRejectsStaleEvents() {
        val queue = seededQueue()
        val playback = TvSharedPlayback(queue)
        val started = control(playback, V2MessageType.PLAY, "a", 1, 0, "start")
        assertEquals("loading", started.snapshot.status)
        val firstId = started.snapshot.playbackId!!
        assertTrue(playback.observe(firstId, "playing", 1_000, 180_000))
        assertEquals("playing", playback.snapshot().status)
        assertTrue(playback.observe(firstId, "paused", 1_500, 180_000))
        assertEquals("paused", playback.snapshot().status)
        assertTrue(playback.observe(firstId, "error", 1_500, 180_000))
        assertEquals("error", playback.snapshot().status)
        assertEquals("ki6GPleDNPg", playback.snapshot().current!!.videoId)
        assertEquals(2, queue.snapshot().entries.size)
        assertTrue(control(playback, V2MessageType.NEXT, "b", 1, 1, "next",
            JSONObject().put("target_playback_id", firstId)).accepted)
        assertFalse(playback.observe(firstId, "playing", 2_000, 180_000))
        assertFalse(playback.observe(firstId, "ended", 180_000, 180_000))
        assertEquals("aS2mCY0o12k", playback.snapshot().current!!.videoId)
        assertEquals(1, queue.snapshot().entries.size)
    }

    @Test fun explicitPlayFromErrorPersistsLoadingBeforeReloadAndKeepsIdentity() {
        val file = MemoryFile()
        val queue = seededQueue(file)
        val dispatched = mutableListOf<String>()
        val playback = TvSharedPlayback(queue, TvPlaybackDriver { action, video, id, _ ->
            val persistedQueue = seededQueueFromFile(file)
            val persisted = persistedQueue.playbackRecord()
            assertEquals("loading", persisted.status) // Commit precedes driver dispatch.
            assertEquals(queue.snapshot().revision, persistedQueue.snapshot().revision)
            assertEquals(video, persisted.current?.videoId)
            assertEquals(id, persisted.playbackId)
            dispatched += action
        })
        val started = control(playback, V2MessageType.PLAY, "a", 1, 0, "start")
        val id = started.snapshot.playbackId!!
        val original = started.snapshot.current!!
        val queueRevision = queue.snapshot().revision
        assertTrue(playback.observe(id, "error", 0, 0))
        val recovered = control(playback, V2MessageType.PLAY, "a", 2, 1, "recover",
            JSONObject().put("target_playback_id", id))
        assertTrue(recovered.accepted)
        assertEquals("loading", recovered.snapshot.status)
        assertEquals(2, recovered.snapshot.revision)
        assertEquals(id, recovered.snapshot.playbackId)
        assertEquals(original, recovered.snapshot.current)
        assertEquals(queueRevision, queue.snapshot().revision)
        assertEquals(listOf("load", "load"), dispatched)
        assertEquals("duplicate_or_stale_command", control(playback, V2MessageType.PLAY,
            "a", 2, 2, "recover", JSONObject().put("target_playback_id", id)).reason)
        assertEquals("stale_playback_revision", control(playback, V2MessageType.PLAY,
            "b", 1, 1, "stale", JSONObject().put("target_playback_id", id)).reason)
        assertEquals("invalid_playback_state", control(playback, V2MessageType.PLAY,
            "b", 2, 2, "while-loading", JSONObject().put("target_playback_id", id)).reason)
        assertEquals(2, dispatched.size)
        assertTrue(playback.observe(id, "playing", 500, 180_000))
        assertEquals("playing", playback.snapshot().status)
        assertTrue(playback.observe(id, "error", 500, 180_000))
        assertEquals("error", seededQueueFromFile(file).playbackRecord().status)
        assertEquals(queueRevision, queue.snapshot().revision)
    }

    @Test fun recoveryStorageFailureAndRevokedVideoNeverDispatchReload() {
        val file = MemoryFile()
        val queue = seededQueue(file)
        val actions = mutableListOf<String>()
        val playback = TvSharedPlayback(queue, TvPlaybackDriver { action, _, _, _ -> actions += action })
        val started = control(playback, V2MessageType.PLAY, "a", 1, 0, "start")
        val id = started.snapshot.playbackId!!
        assertTrue(playback.observe(id, "error", 0, 0))
        file.fail = true
        val failed = control(playback, V2MessageType.PLAY, "a", 2, 1, "retry",
            JSONObject().put("target_playback_id", id))
        assertFalse(failed.accepted)
        assertEquals("error", playback.snapshot().status)
        assertEquals(listOf("load"), actions)
        file.fail = false
        val restored = seededQueueFromFile(file)
        assertEquals("error", restored.playbackRecord().status)

        var approved = true
        val eligibility = TvKaraokeEligibility { video ->
            if (approved) TvEligibleVideo(video, "Karaoke", "Artist", "Channel") else null
        }
        val revokedQueue = TvSharedQueue("session", MemoryFile(), eligibility)
        assertTrue(revokedQueue.mutate(V2MessageType.QUEUE_ADD, "seed", "session", "a", 1, 0,
            JSONObject().put("video_id", "ki6GPleDNPg")).accepted)
        val revokedActions = mutableListOf<String>()
        val controller = TvSharedPlayback(revokedQueue, TvPlaybackDriver { action, _, _, _ ->
            revokedActions += action
        })
        val first = control(controller, V2MessageType.PLAY, "a", 2, 0, "first")
        assertTrue(controller.observe(first.snapshot.playbackId!!, "error", 0, 0))
        approved = false
        val denied = control(controller, V2MessageType.PLAY, "a", 3, 1, "revoked",
            JSONObject().put("target_playback_id", first.snapshot.playbackId))
        assertFalse(denied.accepted)
        assertEquals(listOf("load", "stop"), revokedActions)
        assertNull(controller.snapshot().current)
    }

    @Test fun failedRecoveryDriverReturnsCurrentSongToError() {
        val queue = seededQueue()
        val posted = mutableListOf<() -> Unit>()
        var failLoad = false
        lateinit var playback: TvSharedPlayback
        val driver = TvYouTubePlaybackDriver(
            postToPlayerThread = { posted += it },
            verifyOnWorker = { it() },
            verifyBeforeEmbed = { true },
            execute = { action, _, _, _ ->
                if (action == "load" && failLoad) false to "player_loading"
                else true to "accepted"
            },
            failed = { id, _ -> playback.observe(id!!, "error", 0, 0) },
        )
        playback = TvSharedPlayback(queue, driver)
        val started = control(playback, V2MessageType.PLAY, "a", 1, 0, "start")
        posted.removeAt(0)()
        val id = started.snapshot.playbackId!!
        assertTrue(playback.observe(id, "error", 0, 0))
        failLoad = true
        val recovered = control(playback, V2MessageType.PLAY, "a", 2, 1, "recover",
            JSONObject().put("target_playback_id", id))
        assertTrue(recovered.accepted)
        assertEquals("loading", recovered.snapshot.status)
        posted.removeAt(0)()
        assertEquals("error", playback.snapshot().status)
        assertEquals(id, playback.snapshot().playbackId)
        assertEquals("ki6GPleDNPg", playback.snapshot().current!!.videoId)
        assertEquals(2, queue.snapshot().entries.size)
    }

    private fun seededQueueFromFile(file: MemoryFile): TvSharedQueue = TvSharedQueue("session", file,
        TvKaraokeEligibility { video -> TvEligibleVideo(video, "Karaoke", "Artist", "Channel") })
}
