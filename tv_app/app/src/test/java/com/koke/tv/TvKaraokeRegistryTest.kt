package com.koke.tv

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class TvKaraokeRegistryTest {
    private class MemoryFile : TvEligibilityPersistence {
        var bytes: ByteArray? = null
        override fun read(): ByteArray? = bytes?.copyOf()
        override fun write(bytes: ByteArray) { this.bytes = bytes.copyOf() }
    }

    private val time = 1_700_000_000_000L
    private val id = "aS2mCY0o12k"
    private val second = "gKQSNuRQZJ0"
    private fun submission(video: String = id, reviewer: String = "tv-reviewer") =
        TvReviewSubmission(video, "Reviewed karaoke", "Artist", "Channel", reviewer,
            "Human checked backing, picture and lyrics", true, true, true, true)

    private fun registry(file: MemoryFile, authorizer: TvReviewerAuthority =
        TvReviewerAuthority { it == "tv-reviewer" }, clock: () -> Long = { time }) =
        TvKaraokeRegistry(file, authorizer,
            TvAvailabilityVerifier { TvAvailabilityCheck(it, time - 1000, true, true) }, clock)

    @Test fun onlyAuthorizedManualReviewAndTvAvailabilityCanApprove() {
        val file = MemoryFile()
        val tv = registry(file)
        assertNull(tv.resolve(id))
        assertFalse(tv.approve(submission(reviewer = "ordinary-phone")))
        assertFalse(tv.approve(submission().copy(backingConfirmed = false)))
        assertFalse(tv.approve(submission().copy(embedTested = false)))
        assertNull(tv.resolve(id))
        assertTrue(tv.approve(submission()))
        assertEquals("Reviewed karaoke", tv.resolve(id)?.title)
        assertEquals("tv-reviewer", tv.record(id)?.reviewerId)
        assertEquals(time - 1000, tv.record(id)?.availabilityCheckedAtMs)
        assertEquals("approved", tv.events(id).single().action)
        val unchecked = TvKaraokeRegistry(MemoryFile(), TvReviewerAuthority { true },
            TvAvailabilityVerifier { null }) { time }
        assertFalse(unchecked.approve(submission()))
        assertNull(unchecked.resolve(id))
    }

    @Test fun queueIgnoresFabricatedApprovalAndRevocationBlocksPlayback() {
        val registry = registry(MemoryFile())
        val queue = TvSharedQueue("session", object : TvQueuePersistence {
            var bytes: ByteArray? = null
            override fun read() = bytes
            override fun write(bytes: ByteArray) { this.bytes = bytes }
        }, registry) { time }
        fun add(video: String, command: String, seq: Long, revision: Long) =
            queue.mutate(V2MessageType.QUEUE_ADD, command, "session", "participant",
                seq, revision, JSONObject().put("video_id", video)
                    .put("approved", true).put("reviewer_id", "tv-reviewer")
                    .put("title", "fabricated approval"))
        assertEquals("video_not_eligible_on_tv", add(id, "a", 1, 0).reason)
        assertTrue(registry.approve(submission()))
        assertTrue(add(id, "b", 2, 0).accepted)
        assertEquals("Reviewed karaoke", queue.snapshot().entries.single().title)
        val actions = mutableListOf<String>()
        val playback = TvSharedPlayback(queue, TvPlaybackDriver { action, _, _, _ ->
            actions += action
        })
        assertTrue(registry.revoke(id, "tv-reviewer", "No longer eligible"))
        assertNull(registry.resolve(id))
        assertEquals(listOf("approved", "revoked"), registry.events(id).map { it.action })
        val start = playback.command(V2MessageType.PLAY, "play", "participant",
            3, 0, JSONObject())
        assertFalse(start.accepted)
        assertEquals("queue_empty", start.reason)
        assertTrue(actions.isEmpty())
        assertTrue(queue.snapshot().entries.isEmpty())
        assertEquals("video_not_eligible_on_tv",
            add(id, "c", 4, queue.snapshot().revision).reason)
    }

    @Test fun activePlaybackStopsOnRevocationAndSkipsRevokedUpcoming() {
        val registry = registry(MemoryFile())
        assertTrue(registry.approve(submission()))
        assertTrue(registry.approve(submission(second)))
        val queue = TvSharedQueue("session", object : TvQueuePersistence {
            var bytes: ByteArray? = null
            override fun read() = bytes
            override fun write(bytes: ByteArray) { this.bytes = bytes }
        }, registry) { time }
        for ((index, video) in listOf(id, second).withIndex()) {
            assertTrue(queue.mutate(V2MessageType.QUEUE_ADD, "add-$index", "session",
                "participant", index.toLong() + 1, index.toLong(),
                JSONObject().put("video_id", video)).accepted)
        }
        val actions = mutableListOf<String>()
        val playback = TvSharedPlayback(queue, TvPlaybackDriver { action, _, _, _ ->
            actions += action
        })
        assertTrue(playback.command(V2MessageType.PLAY, "start", "participant",
            3, 0, JSONObject()).accepted)
        assertEquals(id, playback.snapshot().current?.videoId)
        assertTrue(registry.revoke(id, "tv-reviewer", "Review withdrawn"))
        assertNull(playback.snapshot().current)
        assertEquals("idle", playback.snapshot().status)
        assertEquals(listOf("load", "stop"), actions)
        assertTrue(registry.revoke(second, "tv-reviewer", "Review withdrawn"))
        assertFalse(playback.command(V2MessageType.PLAY, "next", "participant",
            4, playback.snapshot().revision, JSONObject()).accepted)
        assertEquals(listOf("load", "stop"), actions)
    }

    @Test fun encryptedStoreModelSurvivesRecreationAndUnreadableStoreFailsClosed() {
        val file = MemoryFile()
        assertTrue(registry(file).approve(submission()))
        assertEquals(id, registry(file).resolve(id)?.videoId)
        assertTrue(registry(file).revoke(id, "tv-reviewer", "Withdrawn"))
        assertNull(registry(file).resolve(id))
        assertEquals("revoked", registry(file).record(id)?.status)
        file.bytes = byteArrayOf(1, 2, 3)
        val corrupt = registry(file)
        assertFalse(corrupt.isUsable())
        assertTrue(corrupt.isRevokedOrUnavailable(id))
        assertNull(corrupt.resolve(id))
        assertFalse(corrupt.approve(submission()))
    }

    @Test fun productionReviewerAndAvailabilityGatesRemainClosed() {
        val registry = TvKaraokeRegistry(MemoryFile())
        assertFalse(registry.approve(submission()))
        assertFalse(registry.revoke(id, "ordinary-phone", "Attempted revocation"))
        assertNull(registry.resolve(id))
    }

    @Test fun availabilityMustMatchVideoBePublicEmbeddableAndFresh() {
        val reviewer = TvReviewerAuthority { it == "tv-reviewer" }
        for (bad in listOf(
            TvAvailabilityCheck(second, time, true, true),
            TvAvailabilityCheck(id, time, false, true),
            TvAvailabilityCheck(id, time, true, false),
            TvAvailabilityCheck(id, time - 86_400_001L, true, true),
        )) {
            val registry = TvKaraokeRegistry(MemoryFile(), reviewer,
                TvAvailabilityVerifier { bad }) { time }
            assertFalse(registry.approve(submission()))
            assertNull(registry.resolve(id))
        }
    }

    @Test fun staleAvailabilityIsRefreshedAndFailureFailsClosed() {
        val file = MemoryFile()
        var timeNow = time
        var checks = 0
        var available = true
        val verifier = TvAvailabilityVerifier { video ->
            checks++
            if (available) TvAvailabilityCheck(video, timeNow, true, true) else null
        }
        val tv = TvKaraokeRegistry(file, TvReviewerAuthority { it == "tv-reviewer" },
            verifier) { timeNow }
        assertTrue(tv.approve(submission()))
        assertEquals(1, checks)
        assertNotNull(tv.resolve(id))
        assertEquals(1, checks)
        timeNow += TV_AVAILABILITY_MAX_AGE_MS + 1
        available = false
        assertNull(tv.resolve(id))
        assertEquals(2, checks)
        available = true
        assertNotNull(tv.resolve(id))
        assertEquals(3, checks)
        assertEquals(timeNow, tv.record(id)?.availabilityCheckedAtMs)
        assertNotNull(TvKaraokeRegistry(file, TvReviewerAuthority { false }, verifier) { timeNow }.resolve(id))
        assertTrue(tv.revoke(id, "tv-reviewer", "No longer valid"))
        assertNull(TvKaraokeRegistry(file, TvReviewerAuthority { false }, verifier) { timeNow }.resolve(id))
    }

    @Test fun missingTvKeyRejectsEvenRecentlyCachedApproval() {
        val file = MemoryFile()
        assertTrue(registry(file).approve(submission()))
        val unconfigured = TvKaraokeRegistry(file, TvReviewerAuthority { false },
            object : TvAvailabilityVerifier {
                override fun isConfigured() = false
                override fun check(videoId: String): TvAvailabilityCheck? =
                    error("Unconfigured checker must not be called")
            }) { time }
        assertNull(unconfigured.resolve(id))
        assertFalse(unconfigured.approve(submission()))
    }
}
