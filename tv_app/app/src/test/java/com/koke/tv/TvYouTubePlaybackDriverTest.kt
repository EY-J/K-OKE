package com.koke.tv

import org.junit.Assert.*
import org.junit.Test

class TvYouTubePlaybackDriverTest {
    @Test fun actionsReachPlayerThreadInOrderAndFailureIsReported() {
        val posted = mutableListOf<() -> Unit>()
        val actions = mutableListOf<String>()
        val failures = mutableListOf<Pair<String?, String>>()
        val driver = TvYouTubePlaybackDriver(
            postToPlayerThread = { posted += it },
            execute = { action, video, id, position ->
                actions += "$action:$video:$id:$position"
                if (action == "seek") false to "player_loading" else true to "accepted"
            },
            failed = { id, reason -> failures += id to reason },
        )
        driver.dispatch("load", "ki6GPleDNPg", "playback-1", null)
        driver.dispatch("pause", "ki6GPleDNPg", "playback-1", null)
        driver.dispatch("seek", "ki6GPleDNPg", "playback-1", 10_000)
        driver.dispatch("cue", "ki6GPleDNPg", "playback-1", 10_000)
        driver.dispatch("play", "ki6GPleDNPg", "playback-1", null)
        driver.dispatch("replay", "ki6GPleDNPg", "playback-1", 0)
        driver.dispatch("stop", null, null, null)
        assertTrue(actions.isEmpty())
        posted.forEach { it() }
        assertEquals(listOf("load", "pause", "seek", "cue", "play", "replay", "stop"),
            actions.map { it.substringBefore(':') })
        assertEquals(listOf("playback-1" to "player_loading"), failures)
    }
}
