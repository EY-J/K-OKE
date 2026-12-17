package com.koke.tv

import android.content.Context
import android.util.AtomicFile
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException
import java.util.UUID

internal data class TvEligibleVideo(
    val videoId: String, val title: String, val artist: String, val channel: String,
)

/** Production denies all IDs until the TV has an independently trusted eligibility source. */
internal fun interface TvKaraokeEligibility {
    fun resolve(videoId: String): TvEligibleVideo?
}

/** Screens metadata obtained independently by the TV, never the participant's description. */
internal object TvOpenKaraokeMetadata {
    private val karaokeTerm = Regex("(?i)karaoke|minus[ -]?one|instrumental|sing[ -]?along|backing[ -]?track")
    private val excludedTerm = Regex("(?i)official[ -]?(music[ -]?)?video|official[ -]?audio|live[ -]?performance|reaction")
    fun isEligible(title: String, channel: String): Boolean =
        title.isNotBlank() && title.length <= 160 && channel.isNotBlank() && channel.length <= 120 &&
            karaokeTerm.containsMatchIn("$title $channel") && !excludedTerm.containsMatchIn(title)
}

internal data class TvQueueEntry(
    val id: String, val videoId: String, val title: String, val artist: String,
    val channel: String, val addedById: String, val addedByName: String,
    val createdAtMs: Long,
    val singerName: String = "",
)

internal data class TvQueueSnapshot(val revision: Long, val entries: List<TvQueueEntry>) {
    fun toJson(): JSONObject = JSONObject().put("queue_revision", revision).put("upcoming", JSONArray().also { array ->
        entries.forEachIndexed { index, entry -> array.put(JSONObject()
            .put("queue_entry_id", entry.id).put("video_id", entry.videoId)
            .put("title", entry.title).put("artist", entry.artist).put("channel", entry.channel)
            .put("added_by_participant_id", entry.addedById).put("added_by_display_name", entry.addedByName)
            .put("position", index).put("created_at_ms", entry.createdAtMs)
            .put("singer_name", entry.singerName)) }
    })
}

internal data class TvQueueResult(val accepted: Boolean, val reason: String,
                                  val snapshot: TvQueueSnapshot)

/** Stored with the upcoming queue in one AtomicFile commit. */
internal data class TvPlaybackRecord(
    val revision: Long = 0,
    val playbackId: String? = null,
    val current: TvQueueEntry? = null,
    val status: String = "idle",
    val positionMs: Long = 0,
    val durationMs: Long = 0,
)

internal data class TvPlaybackCommit(
    val accepted: Boolean, val reason: String, val record: TvPlaybackRecord,
    val queueChanged: Boolean = false,
)

private const val PLAYBACK_REPLAY_HISTORY_LIMIT = 256
private const val QUEUE_REPLAY_HISTORY_LIMIT = 256

internal interface TvQueuePersistence {
    fun read(): ByteArray?
    fun write(bytes: ByteArray)
}

internal class AndroidAtomicQueuePersistence(context: Context, private val sessionId: String) : TvQueuePersistence {
    companion object {
        fun deleteExpiredSession(context: Context, sessionId: String) {
            require(Regex("^[A-Za-z0-9_-]{24,80}$").matches(sessionId))
            AtomicFile(File(context.noBackupFilesDir,
                "koke-tv-shared-queue-v2-$sessionId.json")).delete()
        }
    }
    init { require(Regex("^[A-Za-z0-9_-]{24,80}$").matches(sessionId)) }
    private val file = AtomicFile(File(context.noBackupFilesDir, "koke-tv-shared-queue-v2-$sessionId.json"))
    private val legacy = AtomicFile(File(context.noBackupFilesDir, "koke-tv-shared-queue-v2.json"))
    override fun read(): ByteArray? {
        try { return file.openRead().use { it.readBytes() } }
            catch (_: FileNotFoundException) { /* Check the old single-file location. */ }
        val previous = try { legacy.openRead().use { it.readBytes() } }
            catch (_: FileNotFoundException) { return null }
        // A prior session's file is preserved but never loaded into this session.
        return if (JSONObject(String(previous, Charsets.UTF_8)).optString("session_id") == sessionId)
            previous else null
    }
    override fun write(bytes: ByteArray) {
        val output = file.startWrite()
        try { output.write(bytes); file.finishWrite(output) }
        catch (error: Exception) { file.failWrite(output); throw error }
    }
}

/** Serialized, metadata-only queue. A rejected or failed write never changes the in-memory state. */
internal class TvSharedQueue(
    private val sessionId: String,
    private val persistence: TvQueuePersistence,
    private val eligibility: TvKaraokeEligibility = TvKaraokeEligibility { null },
    private val openKaraoke: Boolean = false,
    private val requireIndependentVerification: Boolean = false,
    private val isRevoked: (String) -> Boolean = { false },
    private val now: () -> Long = System::currentTimeMillis,
) {
    private data class State(
        val revision: Long, val entries: List<TvQueueEntry>,
        val highWater: Map<String, Long>, val commands: Set<String>,
        val playback: TvPlaybackRecord = TvPlaybackRecord(),
        val playbackHighWater: Map<String, Long> = emptyMap(),
        val playbackCommands: Set<String> = emptySet(),
    ) {
        fun snapshot() = TvQueueSnapshot(revision, entries.toList())
    }

    private val metadataRetentionMs = 30L * 24 * 60 * 60 * 1000
    private var state: State = (persistence.read()?.let(::decode)
        ?: State(0, emptyList(), emptyMap(), emptySet())).let { loaded ->
        val cleaned = withoutExpiredMetadata(loaded)
        if (cleaned != loaded) persistence.write(encode(cleaned))
        cleaned
    }

    private fun withoutExpiredMetadata(source: State): State {
        fun clean(entry: TvQueueEntry): TvQueueEntry {
            val age = now() - entry.createdAtMs
            return if (age < 0 || age >= metadataRetentionMs) entry.copy(
                videoId = "", title = "Unavailable video", artist = "", channel = "") else entry
        }
        val updatedEntries = source.entries.map(::clean)
        val updatedPlayback = source.playback.current?.let(::clean)
        if (updatedEntries == source.entries && updatedPlayback == source.playback.current)
            return source
        return source.copy(revision = source.revision + 1, entries = updatedEntries,
            playback = source.playback.copy(current = updatedPlayback))
    }

    @Synchronized fun maintainMetadata(): Boolean {
        val cleaned = withoutExpiredMetadata(state)
        if (cleaned == state) return true
        return try {
            persistence.write(encode(cleaned))
            state = cleaned
            true
        } catch (_: Exception) { false }
    }

    @Synchronized fun snapshot(): TvQueueSnapshot = state.snapshot()

    @Synchronized fun isEligible(videoId: String): Boolean =
        if (openKaraoke) {
            val entry = (state.entries + listOfNotNull(state.playback.current)).firstOrNull { it.videoId == videoId }
            entry != null && now() >= entry.createdAtMs &&
                now() - entry.createdAtMs < metadataRetentionMs &&
                !isRevoked(videoId) && TvOpenKaraokeMetadata.isEligible(entry.title, entry.channel)
        } else eligibility.resolve(videoId)?.videoId == videoId

    @Synchronized fun playbackRecord(): TvPlaybackRecord = state.playback
    @Synchronized fun playbackHistory(): Pair<Map<String, Long>, Set<String>> =
        state.playbackHighWater.toMap() to state.playbackCommands.toSet()

    @Synchronized fun firstEligible(): Pair<Long, TvQueueEntry?> =
        state.revision to state.entries.firstOrNull { isEligible(it.videoId) }

    /** Preserve the previous fail-closed behavior when all upcoming IDs are revoked. */
    @Synchronized fun clearIneligibleUpcoming(): Boolean {
        val before = state
        if (before.entries.isEmpty() || before.entries.any { isEligible(it.videoId) }) return true
        val next = before.copy(revision = before.revision + 1, entries = emptyList())
        return try {
            persistence.write(encode(next))
            state = next
            true
        } catch (_: Exception) { false }
    }

    /**
     * Commits the selected current song and queue removal in a single file write.
     * Playback command history shares the same commit, so a restart cannot replay Next.
     */
    @Synchronized fun commitPlayback(
        next: TvPlaybackRecord, expectedRevision: Long,
        participant: String? = null, commandId: String? = null, sequence: Long? = null,
        selected: TvQueueEntry? = null, expectedQueueRevision: Long? = null,
    ): TvPlaybackCommit {
        val before = state
        fun reject(reason: String) = TvPlaybackCommit(false, reason, before.playback)
        val commandKey = if (participant != null && commandId != null && sequence != null) {
            if (participant.isBlank() || !Regex("^[A-Za-z0-9_-]{1,80}$").matches(commandId) ||
                sequence < 0) return reject("invalid_command")
            val key = "$participant:$commandId"
            if (key in before.playbackCommands ||
                sequence <= (before.playbackHighWater[participant] ?: -1))
                return reject("duplicate_or_stale_command")
            key
        } else null
        if (before.playback.revision != expectedRevision ||
            next.revision != expectedRevision + 1) {
            TvV2Diag.emit("storage_revision_validation", "request" to commandId,
                "accepted" to false, "expected_playback_rev" to expectedRevision,
                "stored_playback_rev" to before.playback.revision,
                "next_playback_rev" to next.revision,
                "queue_rev" to before.revision)
            return reject("stale_playback_revision")
        }
        if (selected != null) {
            if (expectedQueueRevision != before.revision) return reject("stale_queue_revision")
            if (before.entries.firstOrNull { isEligible(it.videoId) }?.id != selected.id ||
                !isEligible(selected.videoId) || next.current?.id != selected.id ||
                next.playbackId.isNullOrBlank()) return reject("video_not_eligible_on_tv")
        }
        if (next.current != null && !isEligible(next.current.videoId))
            return reject("video_not_eligible_on_tv")
        if (next.current != null && before.entries.any { it.id == next.current.id } && selected == null)
            return reject("current_also_upcoming")
        val updated = before.copy(
            revision = before.revision + if (selected != null) 1 else 0,
            entries = if (selected != null) before.entries.drop(
                before.entries.indexOfFirst { it.id == selected.id } + 1) else before.entries,
            playback = next,
            playbackHighWater = if (commandKey != null)
                before.playbackHighWater + (participant!! to sequence!!) else before.playbackHighWater,
            // High-water marks reject older sequences even after old IDs are evicted.
            playbackCommands = if (commandKey != null)
                (before.playbackCommands + commandKey).toList()
                    .takeLast(PLAYBACK_REPLAY_HISTORY_LIMIT).toSet()
                else before.playbackCommands,
        )
        return try {
            persistence.write(encode(updated))
            state = updated
            TvPlaybackCommit(true, "accepted", next, selected != null)
        } catch (_: Exception) { reject("queue_storage_error") }
    }

    /** Measured player state and restart interruption do not consume a command revision. */
    @Synchronized fun updatePlaybackObservation(expectedId: String?, status: String,
                                                  position: Long, duration: Long): Boolean {
        val before = state
        if (before.playback.playbackId != expectedId || position < 0 || duration < 0) return false
        val next = before.playback.copy(status = status, positionMs = position, durationMs = duration)
        return try {
            persistence.write(encode(before.copy(playback = next)))
            state = before.copy(playback = next)
            true
        } catch (_: Exception) { false }
    }

    @Synchronized fun mutate(
        type: V2MessageType, commandId: String, session: String, participant: String,
        sequence: Long, expectedRevision: Long, payload: JSONObject,
        requesterName: String = "",
        verifiedVideo: TvEligibleVideo? = null,
    ): TvQueueResult {
        val before = state
        fun reject(reason: String) = TvQueueResult(false, reason, before.snapshot())
        if (session != sessionId || participant.isBlank() ||
            !Regex("^[A-Za-z0-9_-]{1,80}$").matches(commandId) || sequence < 0) return reject("invalid_command")
        val commandKey = "$participant:$commandId"
        if (commandKey in before.commands || sequence <= (before.highWater[participant] ?: -1))
            return reject("duplicate_or_stale_command")
        if (expectedRevision != before.revision) return reject("stale_revision")
        val next = before.entries.toMutableList()
        when (type) {
            V2MessageType.QUEUE_ADD -> {
                // The hub supplies this name from the authenticated TV member record.
                // Never use a participant-provided singer_name for queue ownership.
                val singer = requesterName.trim()
                val id = payload.optString("video_id")
                if (!Regex("^[A-Za-z0-9_-]{11}$").matches(id)) return reject("invalid_video_id")
                if (next.size >= 30) return reject("queue_full")
                val video = if (openKaraoke) {
                    val candidate = if (requireIndependentVerification) verifiedVideo else
                        TvEligibleVideo(id, payload.optString("title"), "", payload.optString("channel"))
                    if (isRevoked(id) || candidate?.videoId != id ||
                        !TvOpenKaraokeMetadata.isEligible(candidate.title, candidate.channel))
                        return reject("video_not_eligible_on_tv")
                    candidate
                } else eligibility.resolve(id) ?: return reject("video_not_eligible_on_tv")
                if (video.videoId != id || video.title.isBlank() || video.title.length > 160 ||
                    video.artist.length > 120 || video.channel.length > 120) return reject("invalid_eligible_video")
                next.add(TvQueueEntry(UUID.randomUUID().toString(), id, video.title, video.artist,
                    video.channel, participant, requesterName, now(), singer))
            }
            V2MessageType.QUEUE_REMOVE -> {
                val id = payload.optString("queue_entry_id")
                val target = next.firstOrNull { it.id == id } ?: return reject("entry_not_found")
                if (target.addedById != participant) return reject("not_request_owner")
                next.remove(target)
            }
            V2MessageType.QUEUE_REORDER -> {
                val ids = payload.optJSONArray("queue_entry_ids") ?: return reject("invalid_order")
                if (ids.length() != next.size || ids.length() > 30) return reject("invalid_order")
                val ordered = (0 until ids.length()).map { ids.optString(it) }
                if (ordered.toSet().size != next.size || ordered.toSet() != next.map { it.id }.toSet())
                    return reject("invalid_order")
                val byId = next.associateBy { it.id }
                next.clear()
                ordered.forEach { next.add(byId.getValue(it)) }
            }
            V2MessageType.QUEUE_CLEAR -> next.clear()
            else -> return reject("unsupported_queue_command")
        }
        // Queue-only edits must retain the durable current playback, its revision,
        // and replay history. Reconstructing State here reset all three to defaults.
        val updated = before.copy(revision = before.revision + 1, entries = next.toList(),
            highWater = before.highWater + (participant to sequence),
            // Keep recent IDs for diagnostics. The durable per-participant high-water
            // mark continues to reject old commands after their IDs are evicted.
            commands = (before.commands + commandKey).toList()
                .takeLast(QUEUE_REPLAY_HISTORY_LIMIT).toSet())
        return try {
            persistence.write(encode(updated))
            state = updated
            TvQueueResult(true, "accepted", updated.snapshot())
        } catch (_: Exception) { reject("queue_storage_error") }
    }

    private fun encode(value: State): ByteArray = JSONObject()
        .put("schema", 2).put("session_id", sessionId).put("revision", value.revision)
        .put("upcoming", value.snapshot().toJson().getJSONArray("upcoming"))
        .put("high_water", JSONObject(value.highWater))
        .put("commands", JSONArray(value.commands.toList()))
        .put("playback", JSONObject()
            .put("revision", value.playback.revision)
            .put("playback_id", value.playback.playbackId ?: JSONObject.NULL)
            .put("current", value.playback.current?.let(::entryJson) ?: JSONObject.NULL)
            .put("status", value.playback.status)
            .put("position_ms", value.playback.positionMs)
            .put("duration_ms", value.playback.durationMs))
        .put("playback_high_water", JSONObject(value.playbackHighWater))
        .put("playback_commands", JSONArray(value.playbackCommands.toList()))
        .toString().toByteArray(Charsets.UTF_8)

    private fun entryJson(entry: TvQueueEntry): JSONObject = JSONObject()
        .put("queue_entry_id", entry.id).put("video_id", entry.videoId)
        .put("title", entry.title).put("artist", entry.artist).put("channel", entry.channel)
        .put("added_by_participant_id", entry.addedById)
        .put("added_by_display_name", entry.addedByName)
        .put("created_at_ms", entry.createdAtMs).put("singer_name", entry.singerName)

    private fun readEntry(item: JSONObject) = TvQueueEntry(
        item.getString("queue_entry_id"), item.getString("video_id"),
        item.getString("title"), item.getString("artist"), item.getString("channel"),
        item.optString("added_by_participant_id"), item.getString("added_by_display_name"),
        item.getLong("created_at_ms"), item.optString("singer_name"))

    private fun decode(bytes: ByteArray): State {
        require(bytes.size in 2..262_144) { "Invalid TV queue snapshot size" }
        val json = JSONObject(String(bytes, Charsets.UTF_8))
        val schema = json.getInt("schema")
        require(schema in 1..2 && json.getString("session_id") == sessionId)
        val revision = json.getLong("revision")
        require(revision >= 0)
        val array = json.getJSONArray("upcoming")
        require(array.length() <= 30)
        val entries = (0 until array.length()).map { index ->
            val item = array.getJSONObject(index)
            require(item.getInt("position") == index)
            readEntry(item)
        }
        require(entries.map { it.id }.toSet().size == entries.size)
        val high = json.getJSONObject("high_water")
        val highWater = high.keys().asSequence().associateWith { high.getLong(it) }
        val commands = json.getJSONArray("commands")
        require(commands.length() <= 4096)
        val ids = (0 until commands.length()).map { commands.getString(it) }
        require(ids.toSet().size == ids.size)
        val playback = if (schema == 2) {
            val item = json.getJSONObject("playback")
            val current = item.optJSONObject("current")?.let(::readEntry)
            val record = TvPlaybackRecord(item.getLong("revision"),
                item.optString("playback_id").takeUnless { it.isBlank() || it == "null" },
                current, item.getString("status"),
                item.getLong("position_ms"), item.getLong("duration_ms"))
            require(record.revision >= 0 && record.positionMs >= 0 && record.durationMs >= 0)
            require((current == null) == (record.playbackId == null))
            require(current == null || entries.none { it.id == current.id })
            record
        } else TvPlaybackRecord()
        val playbackHigh = if (schema == 2) {
            val item = json.getJSONObject("playback_high_water")
            item.keys().asSequence().associateWith { item.getLong(it) }
        } else emptyMap()
        val playbackIds = if (schema == 2) {
            val item = json.getJSONArray("playback_commands")
            require(item.length() <= PLAYBACK_REPLAY_HISTORY_LIMIT)
            (0 until item.length()).map { item.getString(it) }
        } else emptyList()
        require(playbackIds.toSet().size == playbackIds.size)
        return State(revision, entries, highWater, ids.toSet(), playback,
            playbackHigh, playbackIds.toSet())
    }
}
