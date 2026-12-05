package com.koke.tv

import org.json.JSONObject
import java.util.UUID

/** Initial duration and material position changes are enough for phone estimates. */
internal fun shouldPublishQueueTiming(snapshot: TvPlaybackSnapshot?, playbackId: String?,
                                      positionMs: Long, durationMs: Long): Boolean =
    snapshot != null && playbackId != null && snapshot.playbackId == playbackId &&
        durationMs > 0 && (snapshot.durationMs == 0L ||
            kotlin.math.abs(positionMs - snapshot.positionMs) >= 30_000L)

internal data class TvPlaybackSnapshot(
    val revision: Long,
    val playbackId: String?,
    val current: TvQueueEntry?,
    val status: String,
    val positionMs: Long,
    val durationMs: Long,
) {
    fun toJson(queue: TvQueueSnapshot): JSONObject = JSONObject()
        .put("playback_revision", revision)
        .put("playback_id", playbackId ?: JSONObject.NULL)
        .put("status", status).put("position_ms", positionMs).put("duration_ms", durationMs)
        .put("queue_revision", queue.revision)
        .put("upcoming", queue.toJson().getJSONArray("upcoming"))
        .put("current", current?.let { entry -> JSONObject()
            .put("queue_entry_id", entry.id).put("video_id", entry.videoId)
            .put("title", entry.title).put("artist", entry.artist).put("channel", entry.channel)
            .put("added_by_participant_id", entry.addedById)
            .put("added_by_display_name", entry.addedByName)
            .put("created_at_ms", entry.createdAtMs)
            .put("singer_name", entry.singerName) } ?: JSONObject.NULL)
}

internal data class TvPlaybackResult(val accepted: Boolean, val reason: String,
                                     val snapshot: TvPlaybackSnapshot, val queueChanged: Boolean = false)

/** A TV-owned command sink. An accepted request is not proof of audible playback. */
internal fun interface TvPlaybackDriver {
    fun dispatch(action: String, videoId: String?, playbackId: String?, positionMs: Long?)
}

/** Test-gated V2 playback state machine. PairingServer does not enable its network command path. */
internal class TvSharedPlayback(
    private val queue: TvSharedQueue,
    private val driver: TvPlaybackDriver = TvPlaybackDriver { _, _, _, _ -> },
) {
    private var current: TvQueueEntry? = queue.playbackRecord().current
    private var playbackId: String? = queue.playbackRecord().playbackId
    private var status = queue.playbackRecord().status
    private var positionMs = queue.playbackRecord().positionMs
    private var durationMs = queue.playbackRecord().durationMs
    private var revision = queue.playbackRecord().revision
    private val highWater = HashMap<String, Long>()
    private val consumed = HashSet<String>()
    private var interruptionPending = current != null
    private var consecutivePermanentSkips = 0
    private var lastTransitionReason = if (current == null) "startup_idle" else "restored_current"

    /** Shared selection for manual Next and player-driven advancement. Commit follows separately. */
    private fun promoteFirstUpcoming(selection: Pair<Long, TvQueueEntry?>): Pair<Long, TvQueueEntry?> {
        val (queueRevision, eligible) = selection
        current = eligible
        playbackId = if (eligible == null) null else UUID.randomUUID().toString()
        status = if (eligible == null) "idle" else "loading"
        positionMs = 0
        durationMs = 0
        return queueRevision to eligible
    }

    init {
        val (savedHighWater, savedCommands) = queue.playbackHistory()
        highWater.putAll(savedHighWater)
        consumed.addAll(savedCommands)
        ensureInterrupted()
    }

    private fun record() = TvPlaybackRecord(revision, playbackId, current,
        status, positionMs, durationMs)

    private fun restore(saved: TvPlaybackRecord) {
        revision = saved.revision
        playbackId = saved.playbackId
        current = saved.current
        status = saved.status
        positionMs = saved.positionMs
        durationMs = saved.durationMs
    }

    /** A process restart cannot imply that the WebView is still playing. */
    private fun ensureInterrupted(): Boolean {
        if (!interruptionPending) return true
        if (!queue.updatePlaybackObservation(playbackId, "interrupted", positionMs, durationMs))
            return false
        status = "interrupted"
        interruptionPending = false
        return true
    }

    private fun reconcileCurrent(): Boolean {
        val selected = current ?: return false
        if (queue.isEligible(selected.videoId)) return false
        val previous = record()
        current = null
        playbackId = null
        status = "idle"
        positionMs = 0
        durationMs = 0
        revision++
        val committed = queue.commitPlayback(record(), previous.revision)
        if (!committed.accepted) {
            restore(previous)
            return false
        }
        lastTransitionReason = "eligibility_reconciliation"
        runCatching { driver.dispatch("stop", null, null, null) }
        return true
    }

    @Synchronized fun snapshot(): TvPlaybackSnapshot {
        ensureInterrupted()
        reconcileCurrent()
        return TvPlaybackSnapshot(revision, playbackId, current,
            if (interruptionPending && current != null) "interrupted" else status,
            positionMs, durationMs)
    }

    /** Read-only diagnostic access; unlike snapshot(), never reconciles state. */
    @Synchronized fun diagnosticRevision(): Long = revision
    @Synchronized fun diagnosticLastTransitionReason(): String = lastTransitionReason

    /** TV-local recovery uses the same durable, revisioned transition as a phone command. */
    @Synchronized fun recoverFailedCurrent(
        type: V2MessageType, expectedPlaybackId: String, expectedRevision: Long,
    ): TvPlaybackResult {
        val before = snapshot()
        if (type !in setOf(V2MessageType.PLAY, V2MessageType.NEXT) ||
            before.status != "error" || before.playbackId != expectedPlaybackId ||
            before.revision != expectedRevision)
            return TvPlaybackResult(false, "stale_recovery_state", before)
        val localParticipant = "tv-local"
        val nextSequence = (highWater[localParticipant] ?: -1L) + 1L
        return command(type, UUID.randomUUID().toString(), localParticipant,
            nextSequence, expectedRevision,
            JSONObject().put("target_playback_id", expectedPlaybackId))
    }

    /**
     * The authenticated queue-add path may start an idle session. The same
     * queue-to-current commit used by explicit Play runs before player dispatch.
     * Null means a current song already owns playback, or no eligible song exists.
     */
    @Synchronized fun autoplayFirstQueued(): TvPlaybackResult? {
        if (!ensureInterrupted()) return TvPlaybackResult(false, "queue_storage_error", snapshot())
        reconcileCurrent()
        if (current != null || status != "idle") return null
        val selection = queue.firstEligible()
        val eligible = selection.second ?: return null
        val previous = record()
        promoteFirstUpcoming(selection)
        revision = previous.revision + 1
        val committed = queue.commitPlayback(record(), previous.revision,
            selected = eligible, expectedQueueRevision = selection.first)
        if (!committed.accepted) {
            restore(previous)
            return TvPlaybackResult(false, committed.reason, snapshot())
        }
        lastTransitionReason = "autoplay_first"
        TvV2Diag.emit("playback_changed", "reason" to "autoplay_first",
            "previous_playback_rev" to previous.revision, "new_playback_rev" to revision,
            "state" to status, "song_id" to current?.id, "playback_id" to playbackId)
        val dispatched = runCatching { driver.dispatch("load", eligible.videoId, playbackId, null) }
        if (dispatched.isFailure) observe(playbackId!!, "error", 0, 0)
        return TvPlaybackResult(true,
            if (dispatched.isSuccess) "accepted" else "playback_driver_error",
            snapshot(), queueChanged = true)
    }
    @Synchronized fun command(
        type: V2MessageType, commandId: String, participantId: String,
        sequence: Long, expectedRevision: Long, payload: JSONObject,
    ): TvPlaybackResult {
        if (!ensureInterrupted()) return TvPlaybackResult(false, "queue_storage_error", snapshot())
        reconcileCurrent()
        fun reject(reason: String): TvPlaybackResult {
            TvV2Diag.emit(if (reason == "stale_playback_revision") "revision_validation"
                else "command_validation", "request" to commandId,
                "type" to type.name, "accepted" to false, "reason" to reason,
                "expected_playback_rev" to expectedRevision,
                "tv_playback_rev" to revision, "state" to status,
                "current_present" to (current != null))
            return TvPlaybackResult(false, reason, snapshot())
        }
        if (participantId.isBlank() || !Regex("^[A-Za-z0-9_-]{1,80}$").matches(commandId) || sequence < 0)
            return reject("invalid_command")
        val key = "$participantId:$commandId"
        if (key in consumed || sequence <= (highWater[participantId] ?: -1))
            return reject("duplicate_or_stale_command")
        if (revision != expectedRevision) return reject("stale_playback_revision")
        TvV2Diag.emit("revision_validation", "request" to commandId,
            "type" to type.name, "accepted" to true,
            "expected_playback_rev" to expectedRevision,
            "tv_playback_rev" to revision)
        val target = payload.optString("target_playback_id")
        if (type != V2MessageType.PLAY || current != null) {
            if (current == null && type !in setOf(V2MessageType.NEXT, V2MessageType.STOP))
                return reject("no_current_song")
            if (current != null && target != playbackId) return reject("stale_playback_id")
        }
        val previous = record()
        var selected: TvQueueEntry? = null
        var expectedQueueRevision: Long? = null
        var action: String
        var actionPosition: Long? = null
        when (type) {
            V2MessageType.PLAY -> {
                if (current == null) {
                    val (queueRevision, eligible) = queue.firstEligible()
                    if (eligible == null) {
                        if (!queue.clearIneligibleUpcoming()) return reject("queue_storage_error")
                        return reject("queue_empty")
                    }
                    val promoted = promoteFirstUpcoming(queueRevision to eligible)
                    selected = promoted.second
                    expectedQueueRevision = promoted.first
                    action = "load"
                } else {
                    if (status !in setOf("paused", "ended", "requested_pause", "interrupted", "error"))
                        return reject("invalid_playback_state")
                    action = if (status in setOf("interrupted", "error")) "load" else "play"
                    if (action == "load") actionPosition = positionMs
                    status = if (action == "load") "loading" else "requested_play"
                }
            }
            V2MessageType.PAUSE -> {
                if (status !in setOf("playing", "requested_play")) return reject("invalid_playback_state")
                status = "requested_pause"
                action = "pause"
            }
            V2MessageType.SEEK -> {
                if (!payload.has("delta_ms") || durationMs <= 0) return reject("duration_unknown")
                val delta = payload.optLong("delta_ms", Long.MAX_VALUE)
                if (delta !in -600_000L..600_000L || delta == 0L) return reject("invalid_seek")
                positionMs = (positionMs + delta).coerceIn(0L, durationMs)
                action = "seek"
                actionPosition = positionMs
            }
            V2MessageType.REPLAY -> {
                // A new run needs a new identity so a late ENDED from the old
                // run cannot advance the queue after replay begins.
                playbackId = UUID.randomUUID().toString()
                positionMs = 0
                durationMs = 0
                status = "loading"
                action = "load"
                actionPosition = 0
            }
            V2MessageType.NEXT -> {
                val selection = queue.firstEligible()
                val eligible = selection.second
                if (eligible == null && current == null) {
                    if (!queue.clearIneligibleUpcoming()) return reject("queue_storage_error")
                    return reject("queue_empty")
                }
                val promoted = promoteFirstUpcoming(selection)
                selected = promoted.second
                expectedQueueRevision = promoted.first
                action = if (selected == null) "stop" else "load"
            }
            V2MessageType.STOP -> {
                if (current == null) return reject("no_current_song")
                current = null
                playbackId = null
                positionMs = 0
                durationMs = 0
                status = "idle"
                action = "stop"
            }
            else -> return reject("unsupported_playback_command")
        }
        revision = previous.revision + 1
        val committed = queue.commitPlayback(record(), previous.revision,
            participantId, commandId, sequence, selected, expectedQueueRevision)
        if (!committed.accepted) {
            restore(previous)
            return reject(committed.reason)
        }
        highWater[participantId] = sequence
        consumed += key
        lastTransitionReason = "command_${type.name.lowercase()}"
        if (type == V2MessageType.NEXT) consecutivePermanentSkips = 0
        if (consumed.size > 256) consumed.remove(consumed.first())
        val reason = try {
            driver.dispatch(action, current?.videoId, playbackId, actionPosition)
            "accepted"
        } catch (_: Exception) { "playback_driver_error" }
        TvV2Diag.emit("playback_changed", "request" to commandId,
            "previous_playback_rev" to previous.revision,
            "new_playback_rev" to revision, "state" to status,
            "song_id" to current?.id, "playback_id" to playbackId)
        return TvPlaybackResult(true, reason, snapshot(), committed.queueChanged)
    }

    /** TV player callbacks update measured state; a request alone never claims sound or video. */
    @Synchronized fun observe(id: String, measuredStatus: String, position: Long, duration: Long): Boolean {
        if (id != playbackId || measuredStatus !in setOf("loading", "buffering", "playing", "paused",
                "ended", "error", "autoplay_blocked") || position < 0 || duration < 0) return false
        if (measuredStatus == "ended") return completeFromPlayer(id)
        if (reconcileCurrent()) return true
        val previousStatus = status
        val measuredPosition = position.coerceAtMost(duration.takeIf { it > 0 } ?: position)
        if (!queue.updatePlaybackObservation(id, measuredStatus, measuredPosition, duration))
            return false
        status = measuredStatus
        if (measuredStatus == "playing") consecutivePermanentSkips = 0
        durationMs = duration
        positionMs = measuredPosition
        if (previousStatus != measuredStatus) TvV2Diag.emit("playback_observed",
            "playback_rev" to revision, "previous_state" to previousStatus,
            "state" to measuredStatus, "song_id" to current?.id,
            "playback_id" to playbackId)
        return true
    }

    /** One active playback ID can consume at most one upcoming song, including after restart. */
    @Synchronized fun completeFromPlayer(id: String): Boolean =
        advanceFromPlayer(id, permanentFailure = false)

    /** Only the Activity's exact current-video permanent IFrame errors call this. */
    @Synchronized fun skipPermanentError(id: String): Boolean =
        advanceFromPlayer(id, permanentFailure = true)

    private fun advanceFromPlayer(id: String, permanentFailure: Boolean): Boolean {
        if (!ensureInterrupted() || id != playbackId || current == null ||
            status == "interrupted") return false
        if (permanentFailure) {
            if (status != "error" || consecutivePermanentSkips >= 3) return false
        } else if (status !in setOf("playing", "paused", "buffering", "requested_play", "requested_pause"))
            return false
        if (reconcileCurrent()) return false
        val previous = record()
        val (queueRevision, eligible) = promoteFirstUpcoming(queue.firstEligible())
        revision = previous.revision + 1
        val committed = queue.commitPlayback(record(), previous.revision,
            selected = eligible, expectedQueueRevision = queueRevision)
        if (!committed.accepted) {
            restore(previous)
            return false
        }
        lastTransitionReason = if (permanentFailure) "permanent_video_error" else "natural_end"
        if (permanentFailure) consecutivePermanentSkips++ else consecutivePermanentSkips = 0
        TvV2Diag.emit("playback_changed", "reason" to if (permanentFailure) "permanent_video_error" else "natural_end",
            "previous_playback_rev" to previous.revision,
            "new_playback_rev" to revision, "state" to status,
            "song_id" to current?.id, "playback_id" to playbackId)
        runCatching { driver.dispatch(if (eligible == null) "stop" else "load",
            eligible?.videoId, playbackId, null) }.onFailure {
            if (eligible != null) observe(playbackId!!, "error", 0, 0)
        }
        return true
    }
}
