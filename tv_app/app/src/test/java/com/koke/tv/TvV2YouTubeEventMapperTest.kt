package com.koke.tv

import org.junit.Assert.*
import org.junit.Test

class TvV2YouTubeEventMapperTest {
    private val id = "ki6GPleDNPg"
    private fun status(type: String, value: String, state: String = "loading") =
        TvV2YouTubeEventMapper.status(YouTubeEvent(type, value), id, state)

    @Test fun onlyActualMatchingVideoStatesConfirmPlayback() {
        assertNull(status("ready", ""))
        assertNull(status("state", "5,$id")) // Cue is not Play.
        assertEquals("loading", status("state", "-1,$id"))
        assertEquals("buffering", status("state", "3,$id"))
        assertEquals("playing", status("state", "1,$id"))
        assertEquals("paused", status("state", "2,$id"))
        assertEquals("ended", status("state", "0,$id"))
        assertNull(status("state", "1,aS2mCY0o12k"))
        assertNull(status("time", "1000,2000,aS2mCY0o12k", "playing"))
        assertEquals("playing", status("time", "1000,2000,$id", "playing"))
    }

    @Test fun errorsAreScopedAndDoNotImplyQueueAdvancement() {
        assertEquals("error", status("error", "150,$id"))
        assertEquals("error", status("error", "api_timeout"))
        assertNull(status("error", "150,aS2mCY0o12k"))
        assertEquals("autoplay_blocked", status("autoplay_blocked", id))
        assertNull(status("autoplay_blocked", "aS2mCY0o12k"))
    }

    @Test fun onlyExplicitPermanentVideoErrorsMayAutoSkip() {
        listOf("2", "100", "101", "150").forEach { code ->
            assertTrue(TvV2YouTubeEventMapper.isPermanentVideoError(YouTubeEvent("error", "$code,$id"), id))
        }
        listOf("5", "api_timeout", "api_unavailable", "network").forEach { code ->
            assertFalse(TvV2YouTubeEventMapper.isPermanentVideoError(YouTubeEvent("error", "$code,$id"), id))
        }
        assertFalse(TvV2YouTubeEventMapper.isPermanentVideoError(
            YouTubeEvent("error", "150,aS2mCY0o12k"), id))
        assertFalse(TvV2YouTubeEventMapper.isPermanentVideoError(YouTubeEvent("error", "150"), id))
    }

    @Test fun onlyKnownStartupFailuresQualifyForOneAutomaticRetry() {
        assertTrue(TvV2YouTubeEventMapper.isTransientStartupError(
            YouTubeEvent("error", "api_timeout")))
        assertTrue(TvV2YouTubeEventMapper.isTransientStartupError(
            YouTubeEvent("error", "api_unavailable")))
        listOf("5,$id", "100,$id", "network", "other").forEach {
            assertFalse(TvV2YouTubeEventMapper.isTransientStartupError(YouTubeEvent("error", it)))
        }
    }
}
