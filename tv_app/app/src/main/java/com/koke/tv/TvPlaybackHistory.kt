package com.koke.tv

import android.content.Context
import android.util.AtomicFile
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException

internal data class TvPlayedSong(
    val playbackId: String,
    val videoId: String,
    val title: String,
    val artist: String,
    val channel: String,
    val playedAtMs: Long,
    val durationMs: Long,
) {
    fun toJson(): JSONObject = JSONObject()
        .put("playback_id", playbackId).put("video_id", videoId)
        .put("title", title).put("artist", artist).put("channel", channel)
        .put("played_at_ms", playedAtMs).put("duration_ms", durationMs)
}

internal interface TvPlaybackHistoryPersistence {
    fun read(): ByteArray?
    fun write(bytes: ByteArray)
}

internal class AndroidTvPlaybackHistoryPersistence(context: Context, sessionId: String) :
    TvPlaybackHistoryPersistence {
    init { require(Regex("^[A-Za-z0-9_-]{24,80}$").matches(sessionId)) }
    private val file = AtomicFile(File(context.noBackupFilesDir, "koke-tv-history-v2-$sessionId.json"))
    override fun read(): ByteArray? = try { file.openRead().use { it.readBytes() } }
        catch (_: FileNotFoundException) { null }
    override fun write(bytes: ByteArray) {
        val output = file.startWrite()
        try { output.write(bytes); file.finishWrite(output) }
        catch (error: Exception) { file.failWrite(output); throw error }
    }
}

/** History is metadata only, session-scoped, and committed after a measured PLAYING event. */
internal class TvPlaybackHistory(
    val sessionId: String,
    private val persistence: TvPlaybackHistoryPersistence,
    private val now: () -> Long = System::currentTimeMillis,
) {
    private var revision = 0L
    private var entries = emptyList<TvPlayedSong>()

    init {
        persistence.read()?.let { bytes ->
            require(bytes.size in 2..262_144)
            val source = JSONObject(String(bytes, Charsets.UTF_8))
            require(source.getInt("schema") == 1 && source.getString("session_id") == sessionId)
            val nextRevision = source.getLong("revision")
            val raw = source.getJSONArray("entries")
            require(nextRevision >= 0 && raw.length() <= 50)
            val loaded = (0 until raw.length()).map { index ->
                val item = raw.getJSONObject(index)
                TvPlayedSong(item.getString("playback_id"), item.getString("video_id"),
                    item.getString("title"), item.optString("artist"), item.optString("channel"),
                    item.getLong("played_at_ms"), item.optLong("duration_ms"))
            }
            require(loaded.all(::valid) && loaded.map { it.playbackId }.toSet().size == loaded.size)
            revision = nextRevision
            entries = loaded
        }
    }

    private fun valid(item: TvPlayedSong): Boolean =
        item.playbackId.isNotBlank() &&
            Regex("^[A-Za-z0-9_-]{11}$").matches(item.videoId) &&
            item.title.isNotBlank() && item.title.length <= 160 &&
            item.artist.length <= 120 && item.channel.length <= 120 &&
            item.playedAtMs >= 0 && item.durationMs >= 0

    @Synchronized fun snapshot(): Pair<Long, List<TvPlayedSong>> = revision to entries.toList()

    /** Enrich the original play entry, including after completion, without recording another play. */
    @Synchronized fun updateDuration(playbackId: String, videoId: String, durationMs: Long): Boolean {
        if (durationMs <= 0) return false
        val index = entries.indexOfFirst { it.playbackId == playbackId && it.videoId == videoId }
        if (index < 0 || entries[index].durationMs > 0) return false
        val nextEntries = entries.toMutableList().apply {
            this[index] = this[index].copy(durationMs = durationMs)
        }
        return commit(nextEntries)
    }

    private fun commit(nextEntries: List<TvPlayedSong>): Boolean {
        val nextRevision = revision + 1
        val encoded = JSONObject().put("schema", 1).put("session_id", sessionId)
            .put("revision", nextRevision).put("entries", JSONArray().also { array ->
                nextEntries.forEach { array.put(it.toJson()) }
            }).toString().toByteArray(Charsets.UTF_8)
        try { persistence.write(encoded) } catch (_: Exception) { return false }
        revision = nextRevision
        entries = nextEntries
        return true
    }

    @Synchronized fun record(playing: TvPlaybackSnapshot): TvPlayedSong? {
        val current = playing.current ?: return null
        val id = playing.playbackId ?: return null
        if (playing.status != "playing" || entries.any { it.playbackId == id }) return null
        val entry = TvPlayedSong(id, current.videoId, current.title, current.artist,
            current.channel, now(), playing.durationMs)
        if (!valid(entry)) return null
        val nextEntries = (listOf(entry) + entries).take(50)
        return if (commit(nextEntries)) entry else null
    }
}
