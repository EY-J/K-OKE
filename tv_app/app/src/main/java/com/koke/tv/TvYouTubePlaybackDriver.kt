package com.koke.tv

/**
 * Bridges the TV-owned state machine to the single Activity-owned IFrame player.
 * The command is already durable before this runs. A player failure is reported
 * asynchronously; accepting a command never asserts that picture or sound started.
 */
internal class TvYouTubePlaybackDriver(
    private val postToPlayerThread: (() -> Unit) -> Unit,
    private val execute: (String, String?, String?, Long?) -> Pair<Boolean, String>,
    private val failed: (String?, String) -> Unit,
) : TvPlaybackDriver {
    override fun dispatch(action: String, videoId: String?, playbackId: String?, positionMs: Long?) {
        require(action in setOf("load", "cue", "play", "pause", "seek", "replay", "stop"))
        postToPlayerThread {
            val result = try { execute(action, videoId, playbackId, positionMs) }
                catch (_: Exception) { false to "player_dispatch_failed" }
            if (!result.first) failed(playbackId, result.second)
        }
    }
}
