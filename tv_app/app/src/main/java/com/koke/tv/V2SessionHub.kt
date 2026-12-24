package com.koke.tv

import android.util.Log
import org.java_websocket.WebSocket
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64
import java.util.IdentityHashMap
import java.util.UUID
import java.util.concurrent.Executors
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/** Debug-only, bounded revision tracing. Call sites provide fixed, non-secret fields. */
internal object TvV2Diag {
    fun emit(event: String, vararg fields: Pair<String, Any?>) {
        if (!BuildConfig.DEBUG) return
        val details = fields.joinToString(" ") { (key, value) -> "$key=$value" }
        runCatching { Log.d("KOKE_V2_DIAG",
            "ts=${System.currentTimeMillis()} device=tv event=$event $details") }
    }
}

/** Credentials are supplied by a future secure join flow. Release builds have none in 8B. */
internal data class V2ParticipantCredential(
    val sessionId: String,
    val participantId: String,
    val secret: ByteArray,
    val expiresAtMs: Long,
    val revoked: Boolean = false,
)

internal fun interface V2CredentialProvider {
    fun find(sessionId: String, participantId: String): V2ParticipantCredential?
}

internal val NO_V2_CREDENTIALS = V2CredentialProvider { _, _ -> null }

/** Socket registry and read-only V2 session foundation. No queue or playback authority exists here. */
internal class V2SessionHub(
    private val tvId: String,
    private val credentials: V2CredentialProvider,
    private val send: (WebSocket, JSONObject) -> Unit,
    private val close: (WebSocket, Int, String) -> Unit,
    private val now: () -> Long = System::currentTimeMillis,
    private val joining: V2JoinAuthority? = null,
    private var queue: TvSharedQueue? = null,
    private val queueWritesEnabled: Boolean = false,
    private var playback: TvSharedPlayback? = null,
    private var history: TvPlaybackHistory? = null,
    private val playbackWritesEnabled: Boolean = false,
    private val allowCodeJoin: Boolean = true,
    private val authorityAllowsWrites: () -> Boolean = { true },
    private val openVideoVerifier: TvKaraokeEligibility? = null,
    private val onMeaningfulActivity: () -> Boolean = { true },
    private val shareInvitation: ((String) -> Pair<JSONObject, String>?)? = null,
) {
    private data class Peer(
        val connectionId: String = UUID.randomUUID().toString(),
        var sessionId: String? = null,
        var participantId: String? = null,
        var lastSeenMs: Long = 0,
        var challenge: String? = null,
        var challengeParticipantId: String? = null,
        var challengeExpiresMs: Long = 0,
        var joinChallenge: V2JoinChallenge? = null,
    )

    private data class CachedReply(val clientSequence: Long, val json: String)
    private data class ReplayState(
        var highWater: Long = -1,
        val replies: LinkedHashMap<String, CachedReply> = LinkedHashMap(),
    )

    private val random = SecureRandom()
    private val peers = IdentityHashMap<WebSocket, Peer>()
    private val online = HashMap<Pair<String, String>, WebSocket>()
    private val replay = HashMap<Pair<String, String>, ReplayState>()
    private val pendingAdds = HashMap<Pair<String, String>, String>()
    private val videoWorker = if (openVideoVerifier != null)
        Executors.newSingleThreadExecutor { task ->
            Thread(task, "koke-tv-video-check").apply { isDaemon = true }
        } else null
    private var eventSequence = 0L
    private val queueCommands = setOf(V2MessageType.QUEUE_ADD, V2MessageType.QUEUE_REMOVE,
        V2MessageType.QUEUE_REORDER, V2MessageType.QUEUE_CLEAR)
    private val playbackCommands = setOf(V2MessageType.PLAY, V2MessageType.PAUSE,
        V2MessageType.SEEK, V2MessageType.REPLAY, V2MessageType.NEXT, V2MessageType.STOP)
    private fun sessionMode(): String = TvV2DebugWriteGate.mode(
        queueWritesEnabled && playbackWritesEnabled && authorityAllowsWrites() &&
            queue != null && playback != null)

    private fun canInvite(): Boolean =
        shareInvitation != null && joining?.isOpen() == true && sessionMode() == "tv_authoritative"

    @Synchronized
    fun opened(socket: WebSocket) {
        if (peers.size >= 32) {
            close(socket, 1008, "Too many connections")
            return
        }
        peers[socket] = Peer(lastSeenMs = now())
    }

    @Synchronized
    fun isAuthenticated(socket: WebSocket): Boolean = peers[socket]?.participantId != null

    @Synchronized
    fun participantCount(): Int = online.size

    /** Read-only view of authenticated sockets; saved members may be offline. */
    @Synchronized
    fun connectedParticipantIds(): List<String> = online.keys.map { it.second }.sorted()

    @Synchronized
    fun playbackSnapshot(): TvPlaybackSnapshot? = playback?.snapshot()

    @Synchronized
    fun queueSnapshot(): TvQueueSnapshot? = queue?.snapshot()

    @Synchronized
    fun playbackHistorySnapshot(): Pair<Long, List<TvPlayedSong>> =
        history?.snapshot() ?: (0L to emptyList())

    @Synchronized
    fun closed(socket: WebSocket) = disconnect(socket, V2MessageType.PARTICIPANT_DISCONNECTED)

    private fun disconnect(socket: WebSocket, type: V2MessageType) {
        val peer = peers.remove(socket) ?: return
        val session = peer.sessionId ?: return
        val participant = peer.participantId ?: return
        val key = session to participant
        if (online[key] != socket) return // A newer connection replaced this socket.
        online.remove(key)
        broadcastPresence(type, session, participant, peer.connectionId, socket)
    }

    fun receive(socket: WebSocket, data: JSONObject) {
        if (openVideoVerifier != null && data.optString("type") == V2MessageType.QUEUE_ADD.name) {
            val request = V2Envelope.parse(data)
            if (request != null) {
                val key = synchronized(this) {
                    val peer = peers[socket]
                    val session = peer?.sessionId
                    val participant = peer?.participantId
                    val candidate = if (session != null && participant != null &&
                        online[session to participant] == socket &&
                        validCredential(session, participant) != null &&
                        request.sessionId == session && request.participantId == participant &&
                        request.sequence != null &&
                        request.sequence > (replay[session to participant]?.highWater ?: -1L) &&
                        replay[session to participant]?.replies?.containsKey(request.messageId) != true &&
                        request.revision == queue?.snapshot()?.revision &&
                        authorityAllowsWrites() && queueWritesEnabled &&
                        (joining == null || joining.members().any {
                            it.sessionId == session && it.participantId == participant &&
                                !it.revoked && it.nickname.isNotBlank()
                        }) &&
                        Regex("^[A-Za-z0-9_-]{11}$").matches(request.payload.optString("video_id")))
                        session to participant else null
                    if (candidate != null) {
                        val pendingId = pendingAdds[candidate]
                        if (pendingId != null) {
                            if (pendingId != request.messageId)
                                reply(socket, peer!!, request, false, "verification_in_progress")
                            return // Same request ID awaits the original correlated result.
                        }
                        pendingAdds[candidate] = request.messageId
                    }
                    candidate
                }
                if (key != null) {
                    videoWorker!!.execute {
                        val verified = runCatching {
                            openVideoVerifier?.resolve(request.payload.optString("video_id"))
                        }.getOrNull()
                        synchronized(this) {
                            pendingAdds.remove(key)
                            receiveLocked(socket, data, verified)
                        }
                    }
                    return
                }
            }
        }
        receiveLocked(socket, data)
    }

    @Synchronized private fun receiveLocked(socket: WebSocket, data: JSONObject,
                                            verifiedVideo: TvEligibleVideo? = null) {
        val peer = peers[socket] ?: return
        val envelope = V2Envelope.parse(data)
        if (envelope == null) {
            deny(socket, "invalid_envelope")
            return
        }
        when (envelope.type) {
            V2MessageType.JOIN_SESSION -> beginJoin(socket, peer, envelope)
            V2MessageType.JOIN_PROOF -> finishJoin(socket, peer, envelope)
            V2MessageType.AUTH_RESUME -> beginResume(socket, peer, envelope)
            V2MessageType.AUTH_PROOF -> finishResume(socket, peer, envelope)
            else -> authenticatedMessage(socket, peer, envelope, verifiedVideo)
        }
    }

    private fun source(socket: WebSocket): String =
        runCatching { socket.remoteSocketAddress?.address?.hostAddress }.getOrNull() ?: "unknown"

    private fun beginJoin(socket: WebSocket, peer: Peer, message: V2Envelope) {
        val authority = joining ?: run { deny(socket, "join_not_available_until_8c"); return }
        if (!allowCodeJoin && message.payload.optString("method") == "code") {
            deny(socket, "code_join_unavailable_secure_identity")
            return
        }
        val session = message.sessionId ?: if (message.payload.optString("method") == "code")
            authority.sessionId else null
        if (peer.participantId != null || peer.joinChallenge != null || session == null ||
            peers.values.count { it.joinChallenge != null } >= 16) {
            authority.recordFailure(source(socket))
            deny(socket, "invalid_or_expired_invitation")
            return
        }
        val challenge = authority.begin(message.payload.optString("method"), session,
            message.payload.optString("invitation_id"), message.payload.optString("client_nonce"),
            source(socket))
        if (challenge == null) {
            authority.recordFailure(source(socket))
            deny(socket, "invalid_or_expired_invitation")
            return
        }
        peer.sessionId = session
        peer.joinChallenge = challenge
        send(socket, v2Message(V2MessageType.JOIN_CHALLENGE, UUID.randomUUID().toString(),
            session, sequence = ++eventSequence, revision = 0, payload = JSONObject()
                .put("request_message_id", message.messageId).put("tv_id", tvId)
                .put("server_nonce", challenge.serverNonce)
                .put("server_proof", authority.proof(challenge, "server"))))
    }

    private fun finishJoin(socket: WebSocket, peer: Peer, message: V2Envelope) {
        val authority = joining ?: run { deny(socket, "join_not_available_until_8c"); return }
        val challenge = peer.joinChallenge
        peer.joinChallenge = null // One use, even on invalid proof.
        if (challenge == null || peer.participantId != null || message.sessionId != authority.sessionId) {
            authority.recordFailure(source(socket))
            deny(socket, "invalid_or_expired_invitation")
            return
        }
        val grant = authority.issue(challenge, message.payload.optString("proof"),
            message.payload.optString("pin"), source(socket))
            ?: run { deny(socket, "invalid_or_expired_invitation"); return }
        val member = grant.member
        peer.sessionId = member.sessionId
        peer.participantId = member.participantId
        peer.lastSeenMs = now()
        online[member.sessionId to member.participantId] = socket
        send(socket, v2Message(V2MessageType.JOIN_ACCEPTED, UUID.randomUUID().toString(),
            member.sessionId, member.participantId, ++eventSequence, 0, JSONObject()
                .put("request_message_id", message.messageId).put("sealed_credential", grant.sealed)
                .put("connection_id", peer.connectionId).put("mode", sessionMode())))
        sendSnapshot(socket, peer, message.messageId)
        send(socket, historySnapshot(peer, message.messageId))
        broadcastPresence(V2MessageType.PARTICIPANT_CONNECTED, member.sessionId,
            member.participantId, peer.connectionId, socket, "joined")
    }

    private fun beginResume(socket: WebSocket, peer: Peer, message: V2Envelope) {
        val session = message.sessionId
        val participant = message.participantId
        // A phone reached its original TV over its pinned WSS identity. The
        // expired session ID is retained in encrypted TV storage across boots.
        if (session != null && joining?.wasExpired(session) == true) {
            send(socket, v2Message(V2MessageType.SESSION_EXPIRED,
                UUID.randomUUID().toString(), session, participant,
                ++eventSequence, 0, JSONObject()
                    .put("request_message_id", message.messageId)
                    .put("tv_id", tvId)))
            return
        }
        // A revoked offline member can only learn this from its original TV.
        // The phone verifies this response over its saved certificate-pinned WSS socket.
        if (session != null && participant != null && joining?.members()?.any {
                it.sessionId == session && it.participantId == participant && it.revoked
            } == true) {
            send(socket, v2Message(V2MessageType.PARTICIPANT_REVOKED,
                UUID.randomUUID().toString(), session, participant,
                ++eventSequence, 0, JSONObject()
                    .put("request_message_id", message.messageId).put("tv_id", tvId)
                    .put("participant_id", participant)))
            return
        }
        if (session == null || participant == null || peer.participantId != null ||
            peers.values.count { it.challenge != null } >= 16 && peer.challenge == null ||
            validCredential(session, participant) == null) {
            deny(socket, "invalid_credentials")
            return
        }
        val nonce = ByteArray(24).also(random::nextBytes)
            .let { Base64.getUrlEncoder().withoutPadding().encodeToString(it) }
        peer.challenge = nonce
        peer.challengeParticipantId = participant
        peer.challengeExpiresMs = now() + 10_000
        peer.sessionId = session
        send(socket, v2Message(V2MessageType.AUTH_CHALLENGE, UUID.randomUUID().toString(), session,
            participant, ++eventSequence, 0, JSONObject()
                .put("request_message_id", message.messageId).put("tv_id", tvId).put("nonce", nonce)))
    }

    private fun finishResume(socket: WebSocket, peer: Peer, message: V2Envelope) {
        val session = peer.sessionId
        val participant = message.participantId
        val nonce = peer.challenge
        val challengedParticipant = peer.challengeParticipantId
        peer.challenge = null // One use, including a failed proof.
        peer.challengeParticipantId = null
        val credential = if (session != null && participant != null) validCredential(session, participant) else null
        val valid = credential != null && nonce != null && now() < peer.challengeExpiresMs &&
            message.sessionId == session && participant == challengedParticipant &&
            MessageDigest.isEqual(
                message.payload.optString("proof").toByteArray(Charsets.UTF_8),
                proof(credential.secret, session!!, participant!!, nonce).toByteArray(Charsets.UTF_8),
            )
        if (!valid) {
            deny(socket, "invalid_credentials")
            return
        }
        val key = session to participant
        val old = online.put(key, socket)
        if (old != null && old != socket) {
            // Keep the participant online throughout replacement. The old close callback is ignored.
            peers[old]?.participantId = null
            close(old, 1000, "Reconnected elsewhere")
        }
        peer.participantId = participant
        peer.lastSeenMs = now()
        joining?.touch(session, participant)
        send(socket, v2Message(V2MessageType.AUTH_ACCEPTED, UUID.randomUUID().toString(), session,
            participant, ++eventSequence, 0, JSONObject()
                .put("request_message_id", message.messageId)
                .put("connection_id", peer.connectionId)
                .put("mode", sessionMode())))
        sendSnapshot(socket, peer, message.messageId)
        send(socket, historySnapshot(peer, message.messageId))
        broadcastPresence(V2MessageType.PARTICIPANT_CONNECTED, session, participant,
            peer.connectionId, socket, "reconnected")
    }

    private fun authenticatedMessage(socket: WebSocket, peer: Peer, message: V2Envelope,
                                     verifiedVideo: TvEligibleVideo?) {
        val session = peer.sessionId
        val participant = peer.participantId
        if (session == null || participant == null || message.sessionId != session ||
            message.participantId != participant || online[session to participant] != socket ||
            validCredential(session, participant) == null) {
            deny(socket, "unauthorized")
            if (participant != null) {
                closed(socket)
                close(socket, 1008, "Credential unavailable")
            }
            return
        }
        if ((message.type in queueCommands || message.type in playbackCommands) &&
            pendingAdds.containsKey(session to participant)) {
            reply(socket, peer, message, false, "verification_in_progress")
            return
        }
        // Only a verified participant can extend the idle deadline.
        peer.lastSeenMs = now()
        joining?.touch(session, participant)
        val clientSequence = message.sequence
        if (clientSequence == null) {
            reply(socket, peer, message, false, "missing_sequence")
            return
        }
        val state = replay.getOrPut(session to participant) { ReplayState() }
        val cached = state.replies[message.messageId]
        if (cached != null) {
            if (message.type in queueCommands || message.type in playbackCommands ||
                message.type == V2MessageType.PROFILE_UPDATE)
                reply(socket, peer, message, false, "duplicate_command")
            else if (cached.clientSequence == clientSequence) send(socket, JSONObject(cached.json))
            else reply(socket, peer, message, false, "duplicate_message_id")
            return
        }
        if (clientSequence <= state.highWater) {
            reply(socket, peer, message, false, "stale_sequence")
            return
        }
        state.highWater = clientSequence
        if (message.type == V2MessageType.INVITATION_REQUEST) {
            val offer = if (canInvite()) shareInvitation?.invoke(session) else null
            val payload = JSONObject().put("request_message_id", message.messageId)
                .put("accepted", offer != null)
            if (offer != null) {
                payload.put("invitation", offer.first).put("pin", offer.second)
            }
            // Send only to the authenticated requester. Do not cache a reply containing join secrets.
            send(socket, v2Message(V2MessageType.INVITATION_OFFER, UUID.randomUUID().toString(),
                session, participant, ++eventSequence, 0, payload))
            return
        }
        val response = when (message.type) {
            V2MessageType.HEARTBEAT -> v2Message(V2MessageType.HEARTBEAT_ACK,
                UUID.randomUUID().toString(), session, participant, ++eventSequence, 0,
                JSONObject().put("request_message_id", message.messageId))
            V2MessageType.USER_ACTIVITY -> {
                val recorded = onMeaningfulActivity()
                ack(peer, message, recorded, if (recorded) "recorded" else "session_expired")
            }
            V2MessageType.SNAPSHOT_REQUEST -> snapshot(peer, message.messageId)
            V2MessageType.HISTORY_REQUEST -> historySnapshot(peer, message.messageId)
            V2MessageType.LEAVE_SESSION -> ack(peer, message, true, "left")
            V2MessageType.PROFILE_UPDATE -> {
                val requested = message.payload.opt("nickname")
                val reason = if (requested !is String) "invalid_nickname" else
                    joining?.setNickname(session, participant, requested) ?: "profile_unavailable"
                ack(peer, message, reason == "accepted", reason)
            }
            V2MessageType.QUEUE_ADD, V2MessageType.QUEUE_REMOVE, V2MessageType.QUEUE_REORDER,
            V2MessageType.QUEUE_CLEAR -> queueCommand(peer, message, verifiedVideo)
            V2MessageType.PLAY, V2MessageType.PAUSE, V2MessageType.NEXT,
            V2MessageType.REPLAY, V2MessageType.STOP, V2MessageType.SEEK ->
                playbackCommand(peer, message)
            V2MessageType.PLAY_NOW, V2MessageType.RESUME ->
                ack(peer, message, false, "shared_playback_security_and_eligibility_gate_closed")
            else -> ack(peer, message, false, "server_only_message")
        }
        // The TV alone starts the first eligible song after a successful queue
        // write. A second add sees the current loading/playing song and stays upcoming.
        val autoplay = if (message.type == V2MessageType.QUEUE_ADD &&
            response.getJSONObject("payload").optBoolean("accepted") &&
            playbackWritesEnabled && authorityAllowsWrites())
            playback?.autoplayFirstQueued() else null
        if ((message.type in queueCommands || message.type in playbackCommands ||
                message.type == V2MessageType.PROFILE_UPDATE) &&
                response.optJSONObject("payload")?.optBoolean("accepted") == true) {
            onMeaningfulActivity()
        }
        state.replies[message.messageId] = CachedReply(clientSequence, response.toString())
        if (state.replies.size > 128) state.replies.remove(state.replies.keys.first())
        send(socket, response)
        if (message.type == V2MessageType.PROFILE_UPDATE &&
            response.getJSONObject("payload").optBoolean("accepted")) {
            broadcast(V2MessageType.SESSION_UPDATE, session, JSONObject()
                .put("mode", sessionMode()).put("participant_profiles", profilesJson()))
        }
        if (message.type in queueCommands && response.getJSONObject("payload").optBoolean("accepted")) {
            val current = queue!!.snapshot()
            broadcast(V2MessageType.QUEUE_UPDATED, session, current.toJson())
        }
        if (autoplay?.accepted == true) {
            val currentQueue = queue!!.snapshot()
            broadcast(V2MessageType.PLAYBACK_STATE, session,
                autoplay.snapshot.toJson(currentQueue))
        }
        val activeQueue = queue
        if (message.type in playbackCommands && response.getJSONObject("payload").optBoolean("queue_changed") &&
            activeQueue != null) {
            broadcast(V2MessageType.QUEUE_UPDATED, session, activeQueue.snapshot().toJson())
        }
        if (message.type in playbackCommands && response.getJSONObject("payload").optBoolean("accepted")) {
            val current = playback!!.snapshot()
            broadcast(V2MessageType.PLAYBACK_STATE, session,
                current.toJson(queue?.snapshot() ?: TvQueueSnapshot(0, emptyList())))
        }
        if (message.type == V2MessageType.LEAVE_SESSION) {
            joining?.revoke(session, participant)
            disconnect(socket, V2MessageType.PARTICIPANT_LEFT)
            close(socket, 1000, "Participant left")
        }
    }

    private fun queueCommand(peer: Peer, message: V2Envelope,
                             verifiedVideo: TvEligibleVideo?): JSONObject {
        // PairingServer only opens these gates in an explicitly flagged debug build.
        val activeQueue = queue
        if (!authorityAllowsWrites() || !queueWritesEnabled || activeQueue == null)
            return ack(peer, message, false, "shared_queue_security_and_eligibility_gate_closed")
        val revision = message.revision ?: return ack(peer, message, false, "missing_expected_revision")
        val requesterName = joining?.members()?.firstOrNull {
            it.sessionId == peer.sessionId && it.participantId == peer.participantId && !it.revoked
        }?.nickname ?: ""
        if (message.type == V2MessageType.QUEUE_ADD && joining != null && requesterName.isBlank())
            return ack(peer, message, false, "nickname_required")
        val result = activeQueue.mutate(message.type, message.messageId, peer.sessionId!!,
            peer.participantId!!, message.sequence!!, revision, message.payload,
            requesterName, verifiedVideo)
        return ack(peer, message, result.accepted, result.reason)
    }

    private fun playbackCommand(peer: Peer, message: V2Envelope): JSONObject {
        val activePlayback = playback
        TvV2Diag.emit("command_received", "request" to message.messageId,
            "type" to message.type.name, "client" to peer.connectionId.take(8),
            "generation" to peer.connectionId.take(8),
            "expected_playback_rev" to message.revision,
            "tv_playback_rev" to activePlayback?.diagnosticRevision(),
            "stored_playback_rev" to queue?.playbackRecord()?.revision,
            "queue_rev" to queue?.snapshot()?.revision,
            "event_seq" to eventSequence,
            "last_transition" to activePlayback?.diagnosticLastTransitionReason())
        if (!authorityAllowsWrites() || !playbackWritesEnabled || activePlayback == null)
            return ack(peer, message, false, "shared_playback_security_and_eligibility_gate_closed")
        val expected = message.revision ?: return ack(peer, message, false, "missing_playback_revision")
        val result = activePlayback.command(message.type, message.messageId, peer.participantId!!,
            message.sequence!!, expected, message.payload)
        TvV2Diag.emit("command_result", "request" to message.messageId,
            "type" to message.type.name, "client" to peer.connectionId.take(8),
            "generation" to peer.connectionId.take(8), "accepted" to result.accepted,
            "reason" to result.reason, "expected_playback_rev" to expected,
            "tv_playback_rev" to result.snapshot.revision,
            "stored_playback_rev" to queue?.playbackRecord()?.revision,
            "playback_id" to result.snapshot.playbackId,
            "song_id" to result.snapshot.current?.id,
            "state" to result.snapshot.status,
            "queue_rev" to queue?.snapshot()?.revision,
            "event_seq" to eventSequence,
            "last_transition" to activePlayback.diagnosticLastTransitionReason())
        return v2Message(V2MessageType.COMMAND_ACK, UUID.randomUUID().toString(), peer.sessionId,
            peer.participantId, ++eventSequence, result.snapshot.revision, JSONObject()
                .put("request_message_id", message.messageId)
                .put("accepted", result.accepted).put("reason", result.reason)
                .put("playback_revision", result.snapshot.revision)
                .put("queue_changed", result.queueChanged))
    }

    @Synchronized fun observePlayback(id: String, status: String, position: Long, duration: Long): Boolean {
        val controller = playback ?: return false
        val prior = controller.snapshot()
        if (!controller.observe(id, status, position, duration)) return false
        val current = controller.snapshot()
        val activeHistory = history
        val recorded = if (status == "playing") activeHistory?.record(current) else null
        val enriched = if (recorded == null && duration > 0 && prior.playbackId == id)
            activeHistory?.updateDuration(id, prior.current?.videoId ?: "", duration) == true
            else false
        val session = activeHistory?.sessionId ?: queueSessionId()
        if (session != null) {
            broadcast(V2MessageType.PLAYBACK_STATE, session,
                current.toJson(queue?.snapshot() ?: TvQueueSnapshot(0, emptyList())))
            if (recorded != null) broadcast(V2MessageType.HISTORY_ADDED, session,
                JSONObject().put("history_revision", activeHistory!!.snapshot().first)
                    .put("entry", recorded.toJson()))
            if (enriched) {
                val (revision, entries) = activeHistory!!.snapshot()
                broadcast(V2MessageType.HISTORY_SNAPSHOT, session, JSONObject()
                    .put("available", true).put("history_revision", revision)
                    .put("entries", JSONArray().also { array ->
                        entries.forEach { array.put(it.toJson()) }
                    }))
            }
        }
        return true
    }

    @Synchronized fun skipPermanentVideoError(id: String): Boolean {
        val controller = playback ?: return false
        if (!authorityAllowsWrites() || !playbackWritesEnabled || !controller.skipPermanentError(id))
            return false
        val session = queueSessionId() ?: return true
        val currentQueue = queue?.snapshot() ?: TvQueueSnapshot(0, emptyList())
        broadcast(V2MessageType.QUEUE_UPDATED, session, currentQueue.toJson())
        broadcast(V2MessageType.PLAYBACK_STATE, session, controller.snapshot().toJson(currentQueue))
        return true
    }

    /** Only the TV process calls this; it is not a V2 participant message. */
    @Synchronized fun recoverFailedPlayback(id: String, revision: Long, retry: Boolean): Boolean {
        val controller = playback ?: return false
        if (!authorityAllowsWrites() || !playbackWritesEnabled) return false
        val result = controller.recoverFailedCurrent(
            if (retry) V2MessageType.PLAY else V2MessageType.NEXT, id, revision)
        if (!result.accepted) return false
        val session = queueSessionId() ?: return true
        val currentQueue = queue?.snapshot() ?: TvQueueSnapshot(0, emptyList())
        if (result.queueChanged)
            broadcast(V2MessageType.QUEUE_UPDATED, session, currentQueue.toJson())
        broadcast(V2MessageType.PLAYBACK_STATE, session, result.snapshot.toJson(currentQueue))
        return true
    }

    private fun queueSessionId(): String? = online.keys.firstOrNull()?.first

    @Synchronized fun revoke(session: String, participant: String): Boolean {
        val authority = joining ?: return false
        if (!authority.revoke(session, participant)) return false
        val socket = online[session to participant]
        if (socket != null) {
            send(socket, v2Message(V2MessageType.PARTICIPANT_REVOKED,
                UUID.randomUUID().toString(), session, participant,
                ++eventSequence, 0, JSONObject().put("tv_id", tvId)
                    .put("participant_id", participant)))
            disconnect(socket, V2MessageType.PARTICIPANT_REVOKED)
            close(socket, 1008, "Credential revoked")
        } else {
            broadcast(V2MessageType.PARTICIPANT_REVOKED, session,
                JSONObject().put("participant_id", participant))
        }
        replay.remove(session to participant)
        pendingAdds.remove(session to participant)
        return true
    }

    /** Owner-only lifecycle call; never exposed as a participant message. */
    @Synchronized fun endSession(session: String, expired: Boolean = false) {
        broadcast(if (expired) V2MessageType.SESSION_EXPIRED else V2MessageType.SESSION_ENDED,
            session, JSONObject().put("reason", if (expired) "inactive_24_hours" else "owner_ended")
                .put("tv_id", tvId))
        online.filterKeys { it.first == session }.values.toList().forEach { socket ->
            peers[socket]?.participantId = null
            close(socket, 1008, "Session ended")
        }
        online.keys.removeAll { it.first == session }
        replay.keys.removeAll { it.first == session }
        pendingAdds.keys.removeAll { it.first == session }
        queue = null
        playback = null
        history = null
    }

    @Synchronized fun newSessionFoundation(nextQueue: TvSharedQueue?, nextPlayback: TvSharedPlayback?,
                                           nextHistory: TvPlaybackHistory? = null) {
        replay.clear()
        queue = nextQueue
        playback = nextPlayback
        history = nextHistory
    }

    /** Owner activation is local to the TV; announce the persisted authority to current members. */
    @Synchronized fun publishAuthorityState(session: String) {
        val event = v2Message(V2MessageType.SESSION_UPDATE, UUID.randomUUID().toString(),
            session, sequence = ++eventSequence, revision = 0,
            payload = JSONObject().put("mode", sessionMode()).put("can_invite", canInvite()))
        online.filterKeys { it.first == session }.values.filter { it.isOpen }.forEach { socket ->
            runCatching { send(socket, event) }
                .onFailure { Log.w("KokeV2SessionHub", "V2 authority update delivery failed") }
        }
    }

    private fun validCredential(session: String, participant: String): V2ParticipantCredential? =
        credentials.find(session, participant)?.takeIf {
            it.sessionId == session && it.participantId == participant &&
                !it.revoked && it.expiresAtMs > now() && it.secret.size >= 32
        }

    private fun proof(secret: ByteArray, session: String, participant: String, nonce: String): String {
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(secret, "HmacSHA256"))
        val input = "koke-v2-resume|$tvId|$session|$participant|$nonce"
        return Base64.getUrlEncoder().withoutPadding().encodeToString(
            mac.doFinal(input.toByteArray(Charsets.UTF_8)))
    }

    private fun snapshot(peer: Peer, requestId: String): JSONObject {
        val queueSnapshot = queue?.snapshot() ?: TvQueueSnapshot(0, emptyList())
        val playbackSnapshot = playback?.snapshot() ?: TvPlaybackSnapshot(0, null, null, "idle", 0, 0)
        val playbackJson = playbackSnapshot.toJson(queueSnapshot)
        val participants = JSONArray()
        online.keys.filter { it.first == peer.sessionId }.sortedBy { it.second }.forEach {
            participants.put(JSONObject().put("participant_id", it.second).put("online", true))
        }
        val message = v2Message(V2MessageType.SESSION_SNAPSHOT, UUID.randomUUID().toString(),
            peer.sessionId, peer.participantId, ++eventSequence, queueSnapshot.revision, JSONObject()
                .put("request_message_id", requestId).put("mode", sessionMode())
                .put("can_invite", canInvite())
                .put("participants", participants)
                .put("participant_profiles", profilesJson())
                .put("current", playbackJson.get("current"))
                .put("playback_id", playbackJson.get("playback_id"))
                .put("playback_state", playbackSnapshot.status)
                .put("position_ms", playbackSnapshot.positionMs)
                .put("duration_ms", playbackSnapshot.durationMs)
                .put("playback_revision", playbackSnapshot.revision)
                .put("queue_revision", queueSnapshot.revision)
                .put("upcoming", queueSnapshot.toJson().getJSONArray("upcoming")))
        TvV2Diag.emit("snapshot_published", "request" to requestId,
            "client" to peer.connectionId.take(8), "generation" to peer.connectionId.take(8),
            "playback_rev" to playbackSnapshot.revision,
            "queue_rev" to queueSnapshot.revision,
            "event_seq" to message.optLong("sequence"), "authoritative" to true)
        return message
    }

    private fun historySnapshot(peer: Peer, requestId: String): JSONObject {
        val current = history?.takeIf { it.sessionId == peer.sessionId }
        val (revision, entries) = current?.snapshot() ?: (0L to emptyList())
        return v2Message(V2MessageType.HISTORY_SNAPSHOT, UUID.randomUUID().toString(),
            peer.sessionId, peer.participantId, ++eventSequence, revision, JSONObject()
                .put("request_message_id", requestId).put("available", current != null)
                .put("history_revision", revision).put("entries", JSONArray().also { array ->
                    entries.forEach { array.put(it.toJson()) }
                }))
    }

    private fun sendSnapshot(socket: WebSocket, peer: Peer, requestId: String) =
        send(socket, snapshot(peer, requestId))

    private fun profilesJson(): JSONArray = JSONArray().also { array ->
        joining?.members()?.filter { it.sessionId == joining.sessionId &&
            !it.revoked && it.nickname.isNotBlank() }?.forEach {
            array.put(JSONObject().put("participant_id", it.participantId)
                .put("nickname", it.nickname))
        }
    }

    private fun ack(peer: Peer, message: V2Envelope, accepted: Boolean, reason: String): JSONObject =
        v2Message(V2MessageType.COMMAND_ACK, UUID.randomUUID().toString(), peer.sessionId,
            peer.participantId, ++eventSequence, 0, JSONObject()
                .put("request_message_id", message.messageId)
                .put("accepted", accepted).put("reason", reason))

    private fun reply(socket: WebSocket, peer: Peer, message: V2Envelope, accepted: Boolean, reason: String) =
        send(socket, ack(peer, message, accepted, reason))

    private fun deny(socket: WebSocket, reason: String) = send(socket,
        v2Message(V2MessageType.JOIN_REJECTED, UUID.randomUUID().toString(),
            sequence = ++eventSequence, revision = 0,
            payload = JSONObject().put("reason", reason)))

    private fun broadcastPresence(
        type: V2MessageType, session: String, participant: String,
        connectionId: String, except: WebSocket, reason: String? = null,
    ) {
        broadcast(type, session, JSONObject().put("participant_id", participant)
            .put("connection_id", connectionId).put("reason", reason ?: "offline"), except)
    }

    /** Shared outbound path for later queue/playback/session updates; never targets V1 sockets. */
    @Synchronized
    fun broadcast(type: V2MessageType, session: String, payload: JSONObject, except: WebSocket? = null) {
        require(type in setOf(V2MessageType.PARTICIPANT_CONNECTED,
            V2MessageType.PARTICIPANT_DISCONNECTED, V2MessageType.PARTICIPANT_LEFT,
            V2MessageType.PARTICIPANT_REVOKED, V2MessageType.SESSION_UPDATE,
            V2MessageType.SESSION_ENDED, V2MessageType.SESSION_EXPIRED,
            V2MessageType.QUEUE_UPDATED,
            V2MessageType.PLAYBACK_STATE, V2MessageType.PLAYBACK_ERROR,
            V2MessageType.SONG_ENDED, V2MessageType.HISTORY_ADDED,
            V2MessageType.HISTORY_SNAPSHOT))
        val event = v2Message(type, UUID.randomUUID().toString(), session,
            sequence = ++eventSequence, revision = 0, payload = payload)
        online.filterKeys { it.first == session }.values.filter { it != except && it.isOpen }
            .forEach { send(it, event) }
    }

    /** Called by the TV listener's bounded scheduler. */
    @Synchronized
    fun expireIdle() {
        val current = now()
        peers.entries.toList().forEach { (socket, peer) ->
            if (peer.participantId != null &&
                (current - peer.lastSeenMs > 20_000 ||
                    validCredential(peer.sessionId!!, peer.participantId!!) == null)) {
                closed(socket)
                close(socket, 1008, "Session timed out")
            } else if (peer.participantId == null && current - peer.lastSeenMs > 20_000) {
                peers.remove(socket)
                close(socket, 1008, "Authentication timed out")
            } else if (peer.challenge != null && current >= peer.challengeExpiresMs) {
                peer.challenge = null
                peer.challengeParticipantId = null
            }
            if (peer.joinChallenge != null && current >= peer.joinChallenge!!.expiresAtMs) {
                peer.joinChallenge = null
            }
        }
    }
}
