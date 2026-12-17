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
    val metadataFetchedAtMs: Long = 0,
    val pendingLegacyRefresh: Boolean = false,
) {
    fun toJson(): JSONObject = JSONObject()
        .put("playback_id", playbackId).put("video_id", videoId)
        .put("title", title).put("artist", artist).put("channel", channel)
        .put("played_at_ms", playedAtMs).put("duration_ms", durationMs)
        .put("metadata_fetched_at_ms", metadataFetchedAtMs)
        .put("pending_legacy_refresh", pendingLegacyRefresh)
}

internal interface TvPlaybackHistoryPersistence {
    fun read(): ByteArray?
    fun write(bytes: ByteArray)
}

internal class AndroidTvPlaybackHistoryPersistence(context: Context, sessionId: String) :
    TvPlaybackHistoryPersistence {
    companion object {
        fun deleteExpiredSession(context: Context, sessionId: String) {
            require(Regex("^[A-Za-z0-9_-]{24,80}$").matches(sessionId))
            AtomicFile(File(context.noBackupFilesDir, "koke-tv-history-v2-$sessionId.json")).delete()
        }
    }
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
    private val availability: TvAvailabilityVerifier? = null,
    private val now: () -> Long = System::currentTimeMillis,
) {
    private var revision = 0L
    private var entries = emptyList<TvPlayedSong>()

    init {
        persistence.read()?.let { bytes ->
            require(bytes.size in 2..262_144)
            val source = JSONObject(String(bytes, Charsets.UTF_8))
            val schema = source.getInt("schema")
            require(schema in 1..2 && source.getString("session_id") == sessionId)
            val nextRevision = source.getLong("revision")
            val raw = source.getJSONArray("entries")
            require(nextRevision >= 0 && raw.length() <= 50)
            val loaded = (0 until raw.length()).map { index ->
                val item = raw.getJSONObject(index)
                TvPlayedSong(item.getString("playback_id"), item.getString("video_id"),
                    item.getString("title"), item.optString("artist"), item.optString("channel"),
                    item.getLong("played_at_ms"), item.optLong("duration_ms"),
                    if (schema == 1) 0 else item.optLong("metadata_fetched_at_ms"),
                    schema == 1 || item.optBoolean("pending_legacy_refresh", false))
            }
            require(loaded.all(::valid) && loaded.map { it.playbackId }.toSet().size == loaded.size)
            revision = nextRevision
            entries = loaded
            val current = if (schema == 1) entries.map { it.copy(
                title = "", artist = "", channel = "", metadataFetchedAtMs = 0,
                pendingLegacyRefresh = true) } else withoutExpiredMetadata(entries)
            if (schema == 1 || current != entries) {
                require(commit(current)) { "History metadata cleanup failed" }
            }
        }
    }

    private fun valid(item: TvPlayedSong): Boolean =
        item.playbackId.isNotBlank() &&
            (Regex("^[A-Za-z0-9_-]{11}$").matches(item.videoId) ||
                (item.videoId.isEmpty() && item.title.isEmpty())) &&
            (item.title.isNotBlank() || item.pendingLegacyRefresh || item.videoId.isEmpty()) &&
            item.title.length <= 160 &&
            item.artist.length <= 120 && item.channel.length <= 120 &&
            item.playedAtMs >= 0 && item.durationMs >= 0

    private fun withoutExpiredMetadata(source: List<TvPlayedSong>): List<TvPlayedSong> =
        source.map { item ->
            if (item.pendingLegacyRefresh) return@map item
            val age = now() - item.metadataFetchedAtMs
            if (item.metadataFetchedAtMs <= 0 || age < 0 || age >= 30L * 24 * 60 * 60 * 1000)
                item.copy(videoId = "", title = "", artist = "", channel = "",
                    metadataFetchedAtMs = 0, pendingLegacyRefresh = false)
            else item
        }

    @Synchronized fun maintainMetadata(): Boolean {
        val pending = entries.filter { it.pendingLegacyRefresh && it.videoId.isNotEmpty() }
        if (pending.isNotEmpty()) {
            val refreshed = availability?.metadataBatch(pending.map { it.videoId }.distinct())
            val updated = entries.map { item ->
                if (!item.pendingLegacyRefresh) item else {
                    val video = refreshed?.get(item.videoId)
                    if (video != null) item.copy(title = video.title,
                        artist = video.artist, channel = video.channel,
                        metadataFetchedAtMs = now(), pendingLegacyRefresh = false)
                    else item.copy(videoId = "", title = "", artist = "", channel = "",
                        metadataFetchedAtMs = 0, pendingLegacyRefresh = false)
                }
            }
            if (!commit(updated)) return false
        }
        val current = withoutExpiredMetadata(entries)
        return current == entries || commit(current)
    }

    @Synchronized fun snapshot(): Pair<Long, List<TvPlayedSong>> {
        val safe = withoutExpiredMetadata(entries).map { item ->
            if (item.pendingLegacyRefresh) item.copy(videoId = "", title = "",
                artist = "", channel = "") else item
        }
        return revision to safe
    }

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
        val encoded = JSONObject().put("schema", 2).put("session_id", sessionId)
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
        val entry = withoutExpiredMetadata(listOf(TvPlayedSong(id, current.videoId,
            current.title, current.artist, current.channel, now(), playing.durationMs,
            current.createdAtMs))).single()
        if (!valid(entry)) return null
        val nextEntries = (listOf(entry) + entries).take(50)
        return if (commit(nextEntries)) entry else null
    }
}
