package com.koke.tv

import org.junit.Assert.*
import org.junit.Test

class TvQueueTimingTest {
    private fun snapshot(id: String = "play-1", position: Long = 0,
                         duration: Long = 0) = TvPlaybackSnapshot(1, id,
        TvQueueEntry("song", "ki6GPleDNPg", "Song", "Artist", "Channel",
            "phone", "Phone", 0), "playing", position, duration)

    @Test fun publishesFirstKnownDurationAndBoundedPositionChanges() {
        assertTrue(shouldPublishQueueTiming(snapshot(), "play-1", 1000, 240000))
        assertFalse(shouldPublishQueueTiming(snapshot(duration = 240000), "play-1",
            29000, 240000))
        assertTrue(shouldPublishQueueTiming(snapshot(duration = 240000), "play-1",
            30000, 240000))
        assertTrue(shouldPublishQueueTiming(snapshot(position = 90000, duration = 240000),
            "play-1", 30000, 240000))
    }

    @Test fun rejectsUnknownAndStalePlaybackTiming() {
        assertFalse(shouldPublishQueueTiming(null, "play-1", 0, 240000))
        assertFalse(shouldPublishQueueTiming(snapshot(), "play-2", 30000, 240000))
        assertFalse(shouldPublishQueueTiming(snapshot(), "play-1", 30000, 0))
    }
}
