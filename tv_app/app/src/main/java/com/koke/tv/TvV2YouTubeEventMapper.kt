package com.koke.tv

/** Convert only IFrame callbacks for the selected video into measured V2 state. */
internal object TvV2YouTubeEventMapper {
    /** These report player/API startup trouble rather than a permanently bad video. */
    fun isTransientStartupError(event: YouTubeEvent): Boolean =
        event.type == "error" && event.value in setOf("api_timeout", "api_unavailable")
    fun isPermanentVideoError(event: YouTubeEvent, activeVideoId: String?): Boolean {
        if (event.type != "error" || activeVideoId == null) return false
        val parts = event.value.split(',')
        return parts.size == 2 && parts[1] == activeVideoId &&
            parts[0] in setOf("2", "100", "101", "150")
    }
    fun status(event: YouTubeEvent, activeVideoId: String?, currentState: String): String? {
        val video = activeVideoId ?: return null
        val parts = event.value.split(',')
        return when (event.type) {
            "state" -> {
                if (parts.size != 2 || parts[1] != video) return null
                when (parts[0].toIntOrNull()) {
                    -1 -> "loading"
                    0 -> "ended"
                    1 -> "playing"
                    2 -> "paused"
                    3 -> "buffering"
                    else -> null // 5 is cued; cue is not proof of playback.
                }
            }
            "time" -> if (parts.size == 3 && parts[2] == video &&
                currentState in setOf("playing", "paused", "buffering")) currentState else null
            "error" -> if (parts.size == 1 || parts.size == 2 && parts[1] == video)
                "error" else null
            "autoplay_blocked" -> if (event.value == video) "autoplay_blocked" else null
            else -> null // API READY is not proof that the selected video prepared.
        }
    }
}
