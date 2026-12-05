package com.koke.tv

/** Stage-only metadata; blank legacy singer fields never become requester guesses. */
internal fun stageSingerLabel(snapshot: TvPlaybackSnapshot?): String? =
    snapshot?.current?.singerName?.trim()?.takeIf { it.isNotEmpty() }
        ?.let { "SINGING: $it" }

internal fun stageRecoveryAvailable(snapshot: TvPlaybackSnapshot?): Boolean =
    snapshot?.status == "error" && snapshot.current != null && snapshot.playbackId != null

internal data class TvStageFrame(val width: Float, val height: Float)

/** Fit a 16:9 IFrame surface inside the TV viewport without cropping it. */
internal fun fittedStageFrame(width: Float, height: Float): TvStageFrame {
    require(width > 0f && height > 0f)
    val fittedWidth = minOf(width, height * 16f / 9f)
    return TvStageFrame(fittedWidth, fittedWidth * 9f / 16f)
}

internal data class TvStageQueueRow(val id: String, val title: String, val artist: String?)

private val stageSeparator = Regex("\\s+[-\\u2013\\u2014]\\s+")
private const val stageVideoLabel =
    "(?:official\\s+karaoke|karaoke(?:\\s+(?:version|track|with\\s+lyrics(?:\\s+on\\s+screen)?))?|with\\s+lyrics(?:\\s+on\\s+screen)?|lyrics\\s+on\\s+screen|original\\s+key|backing\\s+vocals|instrumental)"
private val stageBracketLabel = Regex(
    "(?i)\\s*[\\[(](?:(?:hd|4k)\\s+)?$stageVideoLabel[\\])]\\s*$"
)
private val stagePlainLabel = Regex(
    "(?i)\\s+(?:official\\s+karaoke|karaoke\\s+(?:version|track|with\\s+lyrics(?:\\s+on\\s+screen)?)|with\\s+lyrics(?:\\s+on\\s+screen)?|lyrics\\s+on\\s+screen|original\\s+key|backing\\s+vocals|instrumental)\\s*$"
)
private val stageDashLabel = Regex("(?i)\\s+[-\\u2013\\u2014]\\s+$stageVideoLabel\\s*$")

/** Remove recognizable video labels and an exact trailing provider name. */
internal fun cleanStageSongTitle(raw: String, channel: String = ""): String {
    var title = raw.trim().replace(Regex("\\s+"), " ")
    val provider = channel.trim()
    if (provider.isNotEmpty()) {
        for (separator in listOf(" | ", " - ", " – ", " — ")) {
            val suffix = "$separator$provider"
            if (title.endsWith(suffix, ignoreCase = true)) {
                title = title.dropLast(suffix.length).trim()
                break
            }
        }
    }
    repeat(4) {
        title = title.replace(stageDashLabel, "")
            .replace(stageBracketLabel, "")
            .replace(stagePlainLabel, "").trim()
    }
    title = title.replace(Regex("(?i)^(?:official\\s+)?karaoke\\s*[:\\-]\\s*"), "").trim()
    return title.ifEmpty { raw.trim() }
}

/** The queue record remains unchanged; only the Stage projection is cleaned. */
internal fun stageSongDisplay(title: String, artist: String, channel: String): Pair<String, String?> {
    val cleaned = cleanStageSongTitle(title, channel)
    val canonicalArtist = artist.trim().takeIf {
        it.isNotEmpty() && !it.equals(channel.trim(), ignoreCase = true)
    }
    val parts = stageSeparator.split(cleaned, limit = 3)
    if (canonicalArtist != null) {
        val songTitle = if (parts.size == 2) when {
            parts[0].equals(canonicalArtist, ignoreCase = true) -> parts[1]
            parts[1].equals(canonicalArtist, ignoreCase = true) -> parts[0]
            else -> cleaned
        } else cleaned
        return songTitle to canonicalArtist
    }
    if (parts.size != 2) return cleaned to null
    val (possibleArtist, possibleTitle) = parts.map { it.trim() }
    val artistWords = possibleArtist.split(Regex("\\s+")).size
    val titleWords = possibleTitle.split(Regex("\\s+")).size
    val distinctiveArtist = possibleArtist.contains('-') ||
        possibleArtist.matches(Regex("[A-Z]{2,5}"))
    val likelyArtistFirst = possibleArtist.length in 2..60 &&
        possibleTitle.length in 2..100 &&
        possibleArtist.any(Char::isLetter) && possibleTitle.any(Char::isLetter) &&
        !possibleArtist.equals(channel.trim(), ignoreCase = true) &&
        !Regex("(?i)\\b(?:karaoke|lyrics|instrumental)\\b").containsMatchIn(possibleArtist) &&
        !possibleTitle.startsWith("The ", ignoreCase = true) &&
        ((artistWords == 1 && titleWords >= 2 && distinctiveArtist) ||
            (artistWords in 2..3 &&
                (titleWords > artistWords ||
                    (titleWords == artistWords && possibleTitle.any(Char::isDigit))) &&
                possibleArtist != possibleArtist.uppercase()))
    if (!likelyArtistFirst) return cleaned to null
    val displayArtist = if (possibleArtist.equals("a-ha", ignoreCase = true)) "a-ha"
        else possibleArtist
    return possibleTitle to displayArtist
}

internal fun stageQueueRows(upcoming: List<TvQueueEntry>): List<TvStageQueueRow> =
    upcoming.take(3).map { song ->
        val (title, artist) = stageSongDisplay(song.title, song.artist, song.channel)
        TvStageQueueRow(song.id, title, artist)
    }

/** An unchanged TV queue does not restart the temporary overlay timer. */
internal fun stageQueueChangeKey(playbackId: String?, upcoming: List<TvQueueEntry>): String =
    "$playbackId|" + upcoming.joinToString("|") { "${it.id}:${it.title}:${it.artist}:${it.channel}" }
