package com.koke.tv

import org.json.JSONObject
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64
import java.util.UUID
import javax.crypto.SecretKeyFactory
import javax.crypto.Cipher
import javax.crypto.Mac
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec
import javax.crypto.spec.PBEKeySpec

internal data class V2Member(
    val sessionId: String, val participantId: String, val secret: ByteArray,
    val createdAtMs: Long, val lastSeenMs: Long, val expiresAtMs: Long,
    val revoked: Boolean = false,
    val nickname: String = "",
)

internal interface V2MemberRepository {
    fun sessionId(): String?
    /** True only when neither a member file nor its Keystore marker has ever existed. */
    fun isFreshInstall(): Boolean = false
    fun saveSession(id: String)
    fun members(): List<V2Member>
    fun saveMember(member: V2Member)
    fun access(): V2SharedAccess? = null
    fun replaceSession(access: V2SharedAccess): Unit = error("Session rotation unavailable")
    fun rotateExpiredSession(access: V2SharedAccess, expiredId: String): Unit =
        error("Expiry rotation unavailable")
    fun expiredSessionIds(): Set<String> = emptySet()
    fun updateAccess(access: V2SharedAccess): Unit = error("Session update unavailable")
}

internal data class V2SharedAccess(
    val sessionId: String, val active: Boolean, val pin: String,
    val salt: ByteArray, val verifier: ByteArray,
    val attempts: Int = 0, val lockedUntilMs: Long = 0,
    val lastActivityMs: Long = 0,
)

internal data class V2JoinChallenge(
    val method: String, val invitationId: String, val generationId: String, val clientNonce: String,
    val serverNonce: String, val secret: ByteArray, val expiresAtMs: Long,
)

internal data class V2JoinGrant(val member: V2Member, val sealed: String)

/** Short-lived, high-entropy invitations and individual credential issuance. */
internal class V2JoinAuthority(
    private val tvId: String,
    private val repository: V2MemberRepository,
    private val now: () -> Long = System::currentTimeMillis,
) : V2CredentialProvider {
    companion object {
        const val INVITATION_LIFETIME_MS = 600_000L
        const val SESSION_IDLE_LIMIT_MS = 86_400_000L
    }

    private val random = SecureRandom()
    var sessionId: String = repository.sessionId() ?: token(24)
        private set
    private var access: V2SharedAccess? = repository.access()?.takeIf { it.sessionId == sessionId }
    private var invitationId = ""
    private var qrSecret = ByteArray(0)
    private var expiresAtMs = 0L
    private var issued = 0
    private var failures = 0
    private val failuresBySource = HashMap<String, Int>()

    init {
        rotate()
        // Older readable stores predate the session-wide clock. Migrate them
        // once; an unreadable or unwritable store must remain fail-closed.
        val existing = access
        if (existing?.active == true && existing.lastActivityMs == 0L) {
            try {
                val migrated = existing.copy(lastActivityMs = now())
                repository.updateAccess(migrated)
                access = migrated
            } catch (_: Exception) { access = null }
        }
    }

    @Synchronized fun isOpen(): Boolean = access?.active == true

    /** Initial startup may open only a genuinely fresh store. */
    @Synchronized fun openFreshSession(): Boolean =
        repository.isFreshInstall() && openSession()

    /** A closed session can be restarted locally; unreadable state has no valid access record. */
    @Synchronized fun reopenClosedSession(): Boolean =
        access?.active == false && repository.sessionId() == sessionId && openSession()

    @Synchronized fun openSession(): Boolean {
        if (isOpen()) return false
        val nextId = token(24)
        val pin = random.nextInt(1_000_000).toString().padStart(6, '0')
        val salt = ByteArray(32).also(random::nextBytes)
        val next = V2SharedAccess(nextId, true, pin, salt, derive(pin, salt),
            lastActivityMs = now())
        return try {
            repository.replaceSession(next)
            sessionId = nextId
            access = next
            rotate()
            true
        } catch (_: Exception) { false }
    }

    @Synchronized fun closeSession(): Boolean {
        val before = access?.takeIf { it.active } ?: return false
        val closed = before.copy(active = false, pin = "", salt = byteArrayOf(),
            verifier = byteArrayOf(), attempts = 0, lockedUntilMs = 0)
        return try {
            repository.replaceSession(closed) // Atomically drops every member credential.
            access = closed
            rotate()
            true
        } catch (_: Exception) { false }
    }

    @Synchronized fun sharedPin(): String = access?.takeIf { it.active }?.pin ?: ""

    @Synchronized fun wasExpired(session: String): Boolean =
        repository.expiredSessionIds().contains(session)

    @Synchronized fun shouldExpire(playing: Boolean): Boolean {
        val last = access?.takeIf { it.active }?.lastActivityMs ?: return false
        val current = now()
        return !playing && last > 0 && current >= last &&
            current - last >= SESSION_IDLE_LIMIT_MS
    }

    /** TV time alone is authoritative; no phone timestamp is accepted. */
    @Synchronized fun noteMeaningfulActivity(playing: Boolean = false): Boolean {
        val previous = access?.takeIf { it.active } ?: return false
        if (shouldExpire(playing)) return false
        val current = now()
        if (current <= previous.lastActivityMs) return true // Clock rolled back.
        return try {
            val updated = previous.copy(lastActivityMs = current)
            repository.updateAccess(updated)
            access = updated
            true
        } catch (_: Exception) { access = null; false }
    }

    /** Atomically invalidates members and records proof of the expired ID. */
    @Synchronized fun expireAndOpenFreshSession(): Boolean {
        if (!shouldExpire(playing = false)) return false
        val oldId = sessionId
        val nextId = token(24)
        val pin = random.nextInt(1_000_000).toString().padStart(6, '0')
        val salt = ByteArray(32).also(random::nextBytes)
        val next = V2SharedAccess(nextId, true, pin, salt, derive(pin, salt),
            lastActivityMs = now())
        return try {
            repository.rotateExpiredSession(next, oldId)
            sessionId = nextId
            access = next
            rotate()
            true
        } catch (_: Exception) { access = null; false }
    }

    @Synchronized fun invitation(): JSONObject {
        require(isOpen())
        if (now() >= expiresAtMs) rotate()
        return JSONObject().put("protocol_version", 2).put("type", "session.invitation")
            .put("tv_id", tvId).put("tv_name", "K-OKE TV")
            .put("session_id", sessionId).put("invitation_id", invitationId)
            .put("endpoint", "") // Filled by PairingServer with its reachable endpoint.
            .put("token", Base64.getUrlEncoder().withoutPadding().encodeToString(qrSecret))
            .put("pin_required", true)
            .put("expires_at_ms", expiresAtMs)
    }

    /** Share the current TV invitation and PIN as one consistent read. */
    @Synchronized fun invitationForSharing(session: String): Pair<JSONObject, String>? {
        if (session != sessionId || !isOpen()) return null
        if (now() >= expiresAtMs) rotate()
        if (issued >= 16 || failures >= 20) return null
        return invitation() to sharedPin()
    }

    @Synchronized fun manualCode(): String {
        return sharedPin()
    }

    @Synchronized fun expiresAt(): Long {
        if (now() >= expiresAtMs) rotate()
        return expiresAtMs
    }

    @Synchronized fun rotate() {
        invitationId = token(16)
        qrSecret = ByteArray(32).also(random::nextBytes)
        expiresAtMs = now() + INVITATION_LIFETIME_MS
        issued = 0
        failures = 0
        failuresBySource.clear()
    }

    /** TV-local New Invitation changes the guest PIN and QR without dropping members. */
    @Synchronized fun rotateInvitationAndPin(): Boolean {
        val before = access?.takeIf { it.active } ?: return false
        val nextPin = generateSequence {
            random.nextInt(1_000_000).toString().padStart(6, '0')
        }.first { it != before.pin }
        val salt = ByteArray(32).also(random::nextBytes)
        return try {
            val next = before.copy(pin = nextPin, salt = salt,
                verifier = derive(nextPin, salt))
            repository.updateAccess(next)
            access = next
            rotate()
            true
        } catch (_: Exception) {
            access = null // A failed durable update must never leave uncertain join state open.
            false
        }
    }

    @Synchronized fun begin(method: String, session: String, id: String,
                             clientNonce: String, source: String): V2JoinChallenge? {
        if (now() >= expiresAtMs) rotate()
        if (!isOpen() || session != sessionId || issued >= 16 || failures >= 20 ||
            (failuresBySource[source] ?: 0) >= 5 ||
            !Regex("^[A-Za-z0-9_-]{24,80}$").matches(clientNonce)) return null
        val secret = qrSecret.takeIf { method == "qr" && id == invitationId } ?: return null
        return V2JoinChallenge(method, id, invitationId, clientNonce, token(24), secret.copyOf(),
            minOf(expiresAtMs, now() + 10_000))
    }

    fun transcript(challenge: V2JoinChallenge): String =
        "koke-v2-join|$tvId|$sessionId|${challenge.method}|${challenge.invitationId}|" +
            "${challenge.clientNonce}|${challenge.serverNonce}"

    fun proof(challenge: V2JoinChallenge, role: String): String =
        b64(mac(challenge.secret, "${transcript(challenge)}|$role"))

    @Synchronized fun issue(challenge: V2JoinChallenge, suppliedProof: String,
                             pin: String, source: String): V2JoinGrant? {
        if (!isOpen() || now() >= challenge.expiresAtMs || now() >= expiresAtMs ||
            challenge.generationId != invitationId ||
            issued >= 16 || failures >= 20 || (failuresBySource[source] ?: 0) >= 5 ||
            !MessageDigest.isEqual(suppliedProof.toByteArray(Charsets.US_ASCII),
                proof(challenge, "client").toByteArray(Charsets.US_ASCII))) {
            recordFailure(source)
            return null
        }
        if (!verifySharedPin(pin)) {
            recordFailure(source)
            return null
        }
        val timestamp = now()
        val member = V2Member(sessionId, UUID.randomUUID().toString(),
            ByteArray(32).also(random::nextBytes), timestamp, timestamp,
            253_402_300_799_000L) // Session closure, rather than a short TTL, ends access.
        // The encrypted store commits before any credential is sent to the phone.
        repository.saveMember(member)
        issued++
        val plain = JSONObject().put("tv_id", tvId).put("session_id", sessionId)
            .put("participant_id", member.participantId)
            .put("secret", b64(member.secret)).put("expires_at_ms", member.expiresAtMs)
            .toString().toByteArray(Charsets.UTF_8)
        val key = mac(challenge.secret, "${transcript(challenge)}|credential-key")
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"))
        cipher.updateAAD(transcript(challenge).toByteArray(Charsets.UTF_8))
        return V2JoinGrant(member, b64(cipher.iv + cipher.doFinal(plain)))
    }

    @Synchronized fun recordFailure(source: String) {
        failures++
        failuresBySource[source] = (failuresBySource[source] ?: 0) + 1
    }

    @Synchronized override fun find(sessionId: String, participantId: String): V2ParticipantCredential? =
        repository.members().firstOrNull { isOpen() && this.sessionId == sessionId &&
            it.sessionId == sessionId && it.participantId == participantId }
            ?.let { V2ParticipantCredential(it.sessionId, it.participantId, it.secret,
                it.expiresAtMs, it.revoked) }

    @Synchronized fun members(): List<V2Member> = if (isOpen()) repository.members() else emptyList()

    /** The authenticated socket supplies the participant ID; names never confer authority. */
    @Synchronized fun setNickname(session: String, participant: String, requested: String): String {
        if (!isOpen() || session != sessionId) return "invalid_session"
        val nickname = requested.trim().replace(Regex("\\s+"), " ")
        if (nickname.isEmpty() || nickname.length > 20 || nickname.any { it.isISOControl() })
            return "invalid_nickname"
        val members = repository.members()
        val member = members.firstOrNull { it.sessionId == session &&
            it.participantId == participant && !it.revoked } ?: return "invalid_participant"
        if (members.any { it.sessionId == session && !it.revoked &&
                it.participantId != participant && it.nickname.equals(nickname, ignoreCase = true) })
            return "nickname_in_use"
        return try {
            repository.saveMember(member.copy(nickname = nickname))
            "accepted"
        } catch (_: Exception) { "profile_storage_error" }
    }

    @Synchronized fun touch(session: String, participant: String) {
        if (!isOpen() || session != sessionId) return
        repository.members().firstOrNull { it.sessionId == session && it.participantId == participant &&
            !it.revoked && now() - it.lastSeenMs >= 30_000 }
            ?.let { repository.saveMember(it.copy(lastSeenMs = now())) }
    }

    @Synchronized fun revoke(session: String, participant: String): Boolean {
        if (!isOpen() || session != sessionId) return false
        val member = repository.members().firstOrNull {
            it.sessionId == session && it.participantId == participant && !it.revoked
        } ?: return false
        repository.saveMember(member.copy(revoked = true, lastSeenMs = now()))
        return true
    }

    private fun token(size: Int) = b64(ByteArray(size).also(random::nextBytes))

    private fun derive(pin: String, salt: ByteArray): ByteArray {
        val spec = PBEKeySpec(pin.toCharArray(), salt, 210_000, 256)
        return try { SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
            .generateSecret(spec).encoded } finally { spec.clearPassword() }
    }

    private fun verifySharedPin(pin: String): Boolean {
        val before = access?.takeIf { it.active } ?: return false
        if (!Regex("^[0-9]{6}$").matches(pin) || now() < before.lockedUntilMs) return false
        val attempts = if (before.lockedUntilMs > 0) 1 else before.attempts + 1
        val attempted = before.copy(attempts = attempts,
            lockedUntilMs = if (attempts >= 5) now() + 300_000 else 0)
        try { repository.updateAccess(attempted); access = attempted }
            catch (_: Exception) { access = null; return false }
        if (attempts >= 5) return false
        val derived = try { derive(pin, before.salt) } catch (_: Exception) { return false }
        val matches = MessageDigest.isEqual(before.verifier, derived)
        derived.fill(0)
        if (!matches) return false
        val reset = attempted.copy(attempts = 0, lockedUntilMs = 0)
        return try { repository.updateAccess(reset); access = reset; true }
            catch (_: Exception) { access = null; false }
    }
    private fun b64(bytes: ByteArray) = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes)
    private fun mac(secret: ByteArray, text: String): ByteArray = Mac.getInstance("HmacSHA256").run {
        init(SecretKeySpec(secret, "HmacSHA256"))
        doFinal(text.toByteArray(Charsets.UTF_8))
    }
}
