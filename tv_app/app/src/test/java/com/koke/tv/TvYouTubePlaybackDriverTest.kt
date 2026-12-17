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
            verifyOnWorker = { it() },
            verifyBeforeEmbed = { true },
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

    @Test fun loadAndRestoredCueRequireFreshVerificationBeforePlayerDispatch() {
        val workers = mutableListOf<() -> Unit>()
        val posted = mutableListOf<() -> Unit>()
        val actions = mutableListOf<String>()
        val failures = mutableListOf<Pair<String?, String>>()
        var allowed = false
        val driver = TvYouTubePlaybackDriver(
            postToPlayerThread = { posted += it },
            verifyOnWorker = { workers += it },
            verifyBeforeEmbed = { allowed },
            execute = { action, _, _, _ -> actions += action; true to "accepted" },
            failed = { id, reason -> failures += id to reason },
        )
        driver.dispatch("load", "ki6GPleDNPg", "playback-1", null)
        assertTrue(posted.isEmpty())
        workers.removeAt(0)()
        posted.removeAt(0)()
        assertTrue(actions.isEmpty())
        assertEquals(listOf("playback-1" to "video_not_eligible_on_tv"), failures)

        driver.dispatch("cue", "ki6GPleDNPg", "playback-2", 1000)
        workers.removeAt(0)()
        posted.removeAt(0)()
        assertTrue(actions.isEmpty())
        allowed = true
        driver.dispatch("load", "ki6GPleDNPg", "playback-3", null)
        workers.removeAt(0)()
        posted.removeAt(0)()
        assertEquals(listOf("load"), actions)
    }
}
