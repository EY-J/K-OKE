package com.koke.tv

import org.json.JSONObject

/** Phase 8B envelope. V2 does not accept phone-owned queue or playback mutations yet. */
internal enum class V2MessageType {
    JOIN_SESSION, JOIN_CHALLENGE, JOIN_PROOF, JOIN_ACCEPTED, JOIN_REJECTED, LEAVE_SESSION,
    PARTICIPANT_CONNECTED, PARTICIPANT_DISCONNECTED, PARTICIPANT_LEFT, PARTICIPANT_REVOKED,
    AUTH_RESUME, AUTH_CHALLENGE, AUTH_PROOF, AUTH_ACCEPTED,
    PROTOCOL_REJECTED,
    HEARTBEAT, HEARTBEAT_ACK, SNAPSHOT_REQUEST, COMMAND_ACK,
    SESSION_SNAPSHOT, SESSION_UPDATE, SESSION_ENDED, SESSION_EXPIRED, PROFILE_UPDATE,
    USER_ACTIVITY, INVITATION_REQUEST, INVITATION_OFFER,
    HISTORY_REQUEST, HISTORY_SNAPSHOT, HISTORY_ADDED,
    QUEUE_ADD, QUEUE_REMOVE, QUEUE_REORDER, QUEUE_CLEAR, QUEUE_UPDATED,
    PLAY_NOW, PLAY, PAUSE, RESUME, NEXT, REPLAY, STOP, SEEK,
    PLAYBACK_STATE, PLAYBACK_ERROR, SONG_ENDED,
}

internal data class V2Envelope(
    val type: V2MessageType,
    val messageId: String,
    val sessionId: String?,
    val participantId: String?,
    val sequence: Long?,
    val revision: Long?,
    val payload: JSONObject,
) {
    companion object {
        private val ID = Regex("^[A-Za-z0-9_-]{1,80}$")

        fun parse(data: JSONObject): V2Envelope? {
            if (data.optInt("protocol_version", -1) != 2) return null
            val type = V2MessageType.entries.firstOrNull { it.name == data.optString("type") }
                ?: return null
            val messageId = data.optString("message_id")
            if (!ID.matches(messageId)) return null
            val sessionId = if (data.isNull("session_id")) null else
                data.optString("session_id").takeIf { it.isNotEmpty() }
            val participantId = if (data.isNull("participant_id")) null else
                data.optString("participant_id").takeIf { it.isNotEmpty() }
            if (sessionId != null && !ID.matches(sessionId)) return null
            if (participantId != null && !ID.matches(participantId)) return null
            val sequence = if (data.isNull("sequence")) null else data.optLong("sequence", -1)
            val revision = if (data.isNull("revision")) null else data.optLong("revision", -1)
            if (sequence != null && sequence < 0 || revision != null && revision < 0) return null
            val payload = data.optJSONObject("payload") ?: if (data.has("payload")) return null else JSONObject()
            return V2Envelope(type, messageId, sessionId, participantId, sequence, revision, payload)
        }
    }
}

internal fun v2Message(
    type: V2MessageType,
    messageId: String,
    sessionId: String? = null,
    participantId: String? = null,
    sequence: Long? = null,
    revision: Long? = null,
    payload: JSONObject = JSONObject(),
): JSONObject = JSONObject().apply {
    put("protocol_version", 2)
    put("type", type.name)
    put("message_id", messageId)
    put("session_id", sessionId ?: JSONObject.NULL)
    put("participant_id", participantId ?: JSONObject.NULL)
    put("sequence", sequence ?: JSONObject.NULL)
    put("revision", revision ?: JSONObject.NULL)
    put("payload", payload)
}
