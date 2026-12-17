package com.koke.tv

import org.json.JSONObject
import org.json.JSONArray
import org.junit.Assert.*
import org.junit.Test

class TvKaraokeRegistryTest {
    private class MemoryFile : TvEligibilityPersistence {
        var bytes: ByteArray? = null
        var failWrite = false
        override fun read(): ByteArray? = bytes?.copyOf()
        override fun write(bytes: ByteArray) {
            if (failWrite) throw IllegalStateException("storage unavailable")
            this.bytes = bytes.copyOf()
        }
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

    @Test fun legacyRevocationMigratesToIdFreeAuditAndExpiresWithoutBlockingNewVerification() {
        val file = MemoryFile()
        file.bytes = JSONObject().put("schema", 1).put("records", JSONArray().put(JSONObject()
            .put("video_id", id).put("title", "Legacy title")
            .put("artist", "Legacy artist").put("channel", "Legacy channel")
            .put("status", "revoked").put("reviewer_id", "tv-reviewer")
            .put("reviewed_at_ms", time - 1000).put("approval_reason", "Legacy title copied")
            .put("availability_checked_at_ms", time - 1000)
            .put("revoked_at_ms", time).put("revoked_by", "tv-reviewer")
            .put("revocation_reason", "Legacy video copied")))
            .put("events", JSONArray().put(JSONObject().put("video_id", id)
                .put("action", "approved").put("reviewer_id", "tv-reviewer")
                .put("at_ms", time - 1000).put("reason", "Old title"))
                .put(JSONObject().put("video_id", id).put("action", "revoked")
                    .put("reviewer_id", "tv-reviewer").put("at_ms", time)
                    .put("reason", "Old video ID"))).toString().toByteArray()
        var clock = time
        var available = true
        val registry = TvKaraokeRegistry(file, TvReviewerAuthority { false },
            TvAvailabilityVerifier { video ->
                if (available) TvAvailabilityCheck(video, clock, true, true) else null
            }) { clock }
        assertTrue(registry.isRevokedOrUnavailable(id))
        val migrated = JSONObject(String(file.bytes!!))
        assertEquals(2, migrated.getInt("schema"))
        assertFalse(migrated.getJSONArray("events").toString().contains(id))
        assertFalse(migrated.toString().contains("Legacy title copied"))
        assertEquals(2, registry.auditEvents().size)
        clock += 25L * 24 * 60 * 60 * 1000
        registry.maintainAssociations()
        assertTrue(registry.isRevokedOrUnavailable(id))
        available = false
        clock += 30L * 24 * 60 * 60 * 1000
        registry.maintainAssociations()
        assertFalse(registry.isRevokedOrUnavailable(id))
        assertNull(registry.record(id))
        assertEquals(2, registry.auditEvents().size)
        assertTrue(registry.events(id).isEmpty())
        val persisted = JSONObject(String(file.bytes!!))
        assertEquals(0, persisted.getJSONArray("records").length())
        assertFalse(persisted.getJSONArray("events").toString().contains(id))
    }

    @Test fun failedLegacyRewriteRetainsOriginalBytesAndFailsClosed() {
        val file = MemoryFile()
        file.bytes = JSONObject().put("schema", 1)
            .put("records", JSONArray()).put("events", JSONArray())
            .toString().toByteArray()
        val original = file.bytes!!.copyOf()
        file.failWrite = true
        val registry = TvKaraokeRegistry(file)
        assertFalse(registry.isUsable())
        assertTrue(registry.isRevokedOrUnavailable(id))
        assertArrayEquals(original, file.bytes)
    }

    @Test fun expiredAssociationDoesNotBypassIndependentOpenKaraokeVerification() {
        val file = MemoryFile()
        var clock = time
        val registry = TvKaraokeRegistry(file, TvReviewerAuthority { true },
            TvAvailabilityVerifier { TvAvailabilityCheck(it, clock, true, true) }) { clock }
        assertTrue(registry.approve(submission()))
        assertTrue(registry.revoke(id, "tv-reviewer", "Removed"))
        clock += 31L * 24 * 60 * 60 * 1000
        val queue = TvSharedQueue("session", object : TvQueuePersistence {
            override fun read(): ByteArray? = null
            override fun write(bytes: ByteArray) = Unit
        }, openKaraoke = true, requireIndependentVerification = true,
            isRevoked = registry::isRevokedOrUnavailable, now = { clock })
        val payload = JSONObject().put("video_id", id)
        assertEquals("video_not_eligible_on_tv", queue.mutate(V2MessageType.QUEUE_ADD,
            "first", "session", "phone", 1, 0, payload).reason)
        assertTrue(queue.mutate(V2MessageType.QUEUE_ADD,
            "verified", "session", "phone", 2, 0, payload,
            verifiedVideo = TvEligibleVideo(id, "Song Karaoke", "Artist", "Channel"))
            .accepted)
        assertEquals(2, registry.auditEvents().size)
    }

    @Test fun dueAssociationsRefreshInOneBoundedBatch() {
        var clock = time
        var batches = 0
        val verifier = object : TvAvailabilityVerifier {
            override fun check(videoId: String) =
                TvAvailabilityCheck(videoId, clock, true, true)
            override fun checkBatch(videoIds: List<String>): Map<String, TvAvailabilityCheck> {
                batches++
                assertEquals(setOf(id, second), videoIds.toSet())
                return videoIds.associateWith { TvAvailabilityCheck(it, clock, true, true) }
            }
        }
        val registry = TvKaraokeRegistry(MemoryFile(), TvReviewerAuthority { true },
            verifier) { clock }
        assertTrue(registry.approve(submission(id)))
        assertTrue(registry.approve(submission(second)))
        clock += 25L * 24 * 60 * 60 * 1000
        registry.maintainAssociations()
        assertEquals(1, batches)
        assertEquals(clock, registry.record(id)?.availabilityCheckedAtMs)
        assertEquals(clock, registry.record(second)?.availabilityCheckedAtMs)
    }
}
