package com.koke.tv

internal data class TvQueueWaitingRow(
    val id: String,
    val title: String,
    val artist: String?,
    val singer: String?,
    val waitLabel: String,
)

/** Display-only FIFO estimates. A missing measured duration is never guessed. */
internal fun tvQueueWaitingRows(
    upcoming: List<TvQueueEntry>,
    playback: TvPlaybackSnapshot?,
    history: List<TvPlayedSong>,
): List<TvQueueWaitingRow> {
    val current = playback?.current
    val queued = upcoming.filterNot { current != null && it.id == current.id }
    val knownDurations = history.asSequence().filter { it.durationMs in 1..86_400_000 }
        .distinctBy { it.videoId }.associate { it.videoId to it.durationMs }
    var waitMs: Long? = when {
        current == null && (playback == null || playback.status == "idle") -> 0L
        current == null || playback == null || playback.status !in setOf("playing", "paused") -> null
        playback.durationMs <= 0 || playback.positionMs < 0 ||
            playback.positionMs > playback.durationMs -> null
        else -> playback.durationMs - playback.positionMs
    }
    return queued.map { entry ->
        val before = waitMs
        val (title, artist) = stageSongDisplay(entry.title, entry.artist, entry.channel)
        val label = when {
            before == null -> "Estimate unavailable"
            playback?.status == "paused" -> "Paused · about ${minutes(before)} min after resume"
            before == 0L -> "Up next"
            else -> "Est. wait: about ${minutes(before)} min"
        }
        val row = TvQueueWaitingRow(entry.id, title, artist,
            entry.singerName.trim().takeIf { it.isNotEmpty() }, label)
        val duration = knownDurations[entry.videoId]
        waitMs = if (before != null && duration != null &&
            before <= Long.MAX_VALUE - duration) before + duration else null
        row
    }
}

private fun minutes(waitMs: Long): Long = maxOf(1L, (waitMs + 59_999L) / 60_000L)
