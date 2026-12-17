package com.koke.tv

internal fun stageRecoveryAvailable(snapshot: TvPlaybackSnapshot?): Boolean =
    snapshot?.status == "error" && snapshot.current != null && snapshot.playbackId != null

internal enum class TvStageSurface { PLAYER, QUEUE, LEGAL, RECOVERY }

/** Exactly one Stage surface is composed; neither queue nor recovery covers the IFrame. */
internal fun tvStageSurface(panel: TvStageSurface, snapshot: TvPlaybackSnapshot?): TvStageSurface =
    when {
        panel == TvStageSurface.LEGAL -> TvStageSurface.LEGAL
        panel == TvStageSurface.QUEUE -> TvStageSurface.QUEUE
        stageRecoveryAvailable(snapshot) -> TvStageSurface.RECOVERY
        else -> TvStageSurface.PLAYER
    }

internal data class TvStageFrame(val width: Float, val height: Float)

/** Fit a 16:9 IFrame surface inside the TV viewport without cropping it. */
internal fun fittedStageFrame(width: Float, height: Float): TvStageFrame {
    require(width > 0f && height > 0f)
    val fittedWidth = minOf(width, height * 16f / 9f)
    return TvStageFrame(fittedWidth, fittedWidth * 9f / 16f)
}

private val stageSeparator = Regex("\\s+[-\\u2013\\u2014|]\\s+")
private const val stageVideoLabel =
    "(?:official\\s+karaoke(?:\\s+(?:video|instrumental))?|(?:hd|4k)\\s+karaoke|karaoke(?:\\s+(?:songs?\\s+with\\s+lyrics(?:\\s*[-\\u2013\\u2014]\\s*original\\s+key)?|version|track|with\\s+lyrics(?:\\s+on\\s+screen)?|instrumental))?|with\\s+lyrics(?:\\s+on\\s+screen)?|lyrics(?:\\s+on\\s+screen|\\s+video)|original\\s+key|backing\\s+vocals|instrumental)"
private val stageBracketLabel = Regex(
    "(?i)\\s*[\\[(](?:(?:hd|4k)\\s+)?$stageVideoLabel[\\])]\\s*$"
)
private val stagePlainLabel = Regex(
    "(?i)\\s+(?:official\\s+karaoke(?:\\s+video)?|(?:hd|4k)\\s+karaoke|karaoke\\s+(?:version|track|with\\s+lyrics(?:\\s+on\\s+screen)?)|with\\s+lyrics(?:\\s+on\\s+screen)?|lyrics(?:\\s+on\\s+screen|\\s+video)|original\\s+key|backing\\s+vocals|instrumental)\\s*$"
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
    title = title.replace(Regex("\\s+KARAOKE$"), "").trim()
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
    // Exact pairs already present in the owner-provided Songbook. Do not
    // infer direction from a dash alone when there is no structured artist.
    val knownPairs = listOf("The Final Countdown" to "Europe",
        "Take On Me" to "a-ha", "Bad Romance" to "Lady Gaga")
    knownPairs.firstOrNull { (song, singer) ->
        (parts[0].equals(song, true) && parts[1].equals(singer, true)) ||
            (parts[1].equals(song, true) && parts[0].equals(singer, true))
    }?.let { return it }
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
