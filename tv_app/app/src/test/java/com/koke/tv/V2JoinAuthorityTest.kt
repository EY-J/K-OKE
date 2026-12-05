package com.koke.tv

import org.junit.Assert.*
import org.junit.Test
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.Mac
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

class V2JoinAuthorityTest {
    private class MemoryMembers : V2MemberRepository {
        var id: String? = null
        var unreadable = false
        var current: V2SharedAccess? = null
        val members = LinkedHashMap<String, V2Member>()
        override fun sessionId() = id
        override fun isFreshInstall() = id == null && !unreadable
        override fun saveSession(id: String) { this.id = id }
        override fun members() = members.values.toList()
        override fun saveMember(member: V2Member) { members[member.participantId] = member }
        override fun access() = current
        override fun replaceSession(access: V2SharedAccess) {
            id = access.sessionId
            current = access
            members.clear()
        }
        override fun updateAccess(access: V2SharedAccess) { current = access }
    }

    @Test fun onlyFreshStoreAutoOpensAndClosedOrUnreadableStoreStaysClosed() {
        val fresh = MemoryMembers()
        val first = V2JoinAuthority("test-tv", fresh)
        assertTrue(first.openFreshSession())
        assertTrue(first.isOpen())
        assertTrue(Regex("^[0-9]{6}$").matches(first.sharedPin()))
        assertFalse(V2JoinAuthority("test-tv", fresh).openFreshSession())
        assertTrue(first.closeSession())
        assertFalse(V2JoinAuthority("test-tv", fresh).openFreshSession())
        val unreadable = MemoryMembers().apply { this.unreadable = true }
        assertFalse(V2JoinAuthority("test-tv", unreadable).openFreshSession())
    }

    @Test fun nicknameIsSessionScopedUniqueAndPersistsAcrossAuthorityRecreation() {
        val repo = MemoryMembers()
        val authority = V2JoinAuthority("test-tv", repo)
        assertTrue(authority.openSession())
        val session = authority.sessionId
        val first = V2Member(session, "phone-a", ByteArray(32), 1, 1, Long.MAX_VALUE)
        val second = first.copy(participantId = "phone-b")
        repo.saveMember(first)
        repo.saveMember(second)
        assertEquals("invalid_nickname", authority.setNickname(session, "phone-a", "   "))
        assertEquals("accepted", authority.setNickname(session, "phone-a", "  Alex  "))
        assertEquals("nickname_in_use", authority.setNickname(session, "phone-b", "alex"))
        assertEquals("invalid_participant", authority.setNickname(session, "phone-c", "Sam"))
        assertEquals("accepted", authority.setNickname(session, "phone-b", "Sam"))
        assertEquals("Alex", V2JoinAuthority("test-tv", repo).members()
            .first { it.participantId == "phone-a" }.nickname)
    }

    @Test fun invitationLastsExactlyTenMinutesAndReadDoesNotExtendIt() {
        assertEquals(600_000L, V2JoinAuthority.INVITATION_LIFETIME_MS)
        var clock = 1_000_000L
        val authority = V2JoinAuthority("test-tv", MemoryMembers()) { clock }
        assertTrue(authority.openSession())
        val first = authority.invitation()
        val id = first.getString("invitation_id")
        val expiry = first.getLong("expires_at_ms")
        assertEquals(clock + V2JoinAuthority.INVITATION_LIFETIME_MS, expiry)
        assertNotNull(authority.begin("qr", authority.sessionId, id, "a".repeat(32), "first"))

        clock = expiry - 1
        assertEquals(id, authority.invitation().getString("invitation_id"))
        assertEquals(expiry, authority.invitation().getLong("expires_at_ms"))
        val nearExpiry = authority.begin("qr", authority.sessionId, id,
            "b".repeat(32), "second")!!
        assertEquals(expiry, nearExpiry.expiresAtMs)

        clock = expiry
        assertNull(authority.issue(nearExpiry, authority.proof(nearExpiry, "client"),
            authority.sharedPin(), "second"))
        assertNull(authority.begin("qr", authority.sessionId, id,
            "c".repeat(32), "third"))
        val next = authority.invitation()
        assertNotEquals(id, next.getString("invitation_id"))
        assertEquals(clock + V2JoinAuthority.INVITATION_LIFETIME_MS,
            next.getLong("expires_at_ms"))
    }

    @Test fun manualRotationInvalidatesOldQrAndPendingChallenge() {
        var clock = 1_000_000L
        val authority = V2JoinAuthority("test-tv", MemoryMembers()) { clock }
        assertTrue(authority.openSession())
        val old = authority.invitation()
        val oldId = old.getString("invitation_id")
        val pending = authority.begin("qr", authority.sessionId, oldId,
            "a".repeat(32), "first")!!
        clock += 1_000L
        authority.rotate()
        val fresh = authority.invitation()
        assertNotEquals(oldId, fresh.getString("invitation_id"))
        assertEquals(clock + V2JoinAuthority.INVITATION_LIFETIME_MS,
            fresh.getLong("expires_at_ms"))
        assertNull(authority.begin("qr", authority.sessionId, oldId,
            "b".repeat(32), "second"))
        assertNull(authority.issue(pending, authority.proof(pending, "client"),
            authority.sharedPin(), "first"))
    }

    @Test fun ownerOpenedSessionQrAndSharedPinIssueDistinctCredentialsAndRevocation() {
        var clock = 1_000_000L
        val store = MemoryMembers()
        val authority = V2JoinAuthority("test-tv", store) { clock }
        assertFalse(authority.isOpen())
        assertTrue(authority.openSession())
        val pin = authority.sharedPin()
        assertTrue(Regex("^[0-9]{6}$").matches(pin))
        val invitation = authority.invitation()
        val token = invitation.getString("token")
        val qr = authority.begin("qr", authority.sessionId,
            invitation.getString("invitation_id"), "a".repeat(32), "phone-a")!!
        val secondQr = authority.begin("qr", authority.sessionId,
            invitation.getString("invitation_id"), "b".repeat(32), "phone-b")!!
        assertEquals(32, Base64.getUrlDecoder().decode(token).size)
        assertTrue(invitation.getBoolean("pin_required"))
        assertFalse(invitation.toString().contains(pin))
        assertEquals(pin, authority.manualCode())
        val a = authority.issue(qr, authority.proof(qr, "client"), pin, "phone-a")!!
        val b = authority.issue(secondQr, authority.proof(secondQr, "client"), pin, "phone-b")!!
        assertNotEquals(a.member.participantId, b.member.participantId)
        assertFalse(a.member.secret.contentEquals(b.member.secret))
        assertEquals(2, store.members.size)
        assertEquals(a.member.participantId, decrypt(a.sealed, qr, authority).getString("participant_id"))
        assertEquals(b.member.participantId, decrypt(b.sealed, secondQr, authority).getString("participant_id"))
        assertFalse(a.sealed.contains(Base64.getUrlEncoder().withoutPadding().encodeToString(a.member.secret)))
        assertTrue(authority.revoke(authority.sessionId, a.member.participantId))
        assertTrue(authority.find(authority.sessionId, a.member.participantId)!!.revoked)
        assertFalse(authority.find(authority.sessionId, b.member.participantId)!!.revoked)
        clock += 31L * 24 * 60 * 60 * 1000
        assertTrue(authority.find(authority.sessionId, b.member.participantId)!!.expiresAtMs > clock)
    }

    @Test fun expiredRotatedAndInvalidInvitationsFailAndRateLimit() {
        var clock = 1_000_000L
        val authority = V2JoinAuthority("test-tv", MemoryMembers()) { clock }
        assertTrue(authority.openSession())
        val invitation = authority.invitation()
        val wrongId = authority.begin("qr", authority.sessionId, "wrong", "a".repeat(32), "ip")
        assertNull(wrongId)
        val challenge = authority.begin("qr", authority.sessionId,
            invitation.getString("invitation_id"), "a".repeat(32), "ip")!!
        assertNull(authority.issue(challenge, "wrong", authority.sharedPin(), "ip"))
        repeat(4) { authority.recordFailure("ip") }
        assertNull(authority.begin("qr", authority.sessionId,
            invitation.getString("invitation_id"), "b".repeat(32), "ip"))
        val old = authority.begin("qr", authority.sessionId,
            invitation.getString("invitation_id"), "b".repeat(32), "other")!!
        authority.rotate()
        assertNull(authority.issue(old, authority.proof(old, "client"), authority.sharedPin(), "other"))
        clock += V2JoinAuthority.INVITATION_LIFETIME_MS + 1
        assertNull(authority.issue(challenge, authority.proof(challenge, "client"),
            authority.sharedPin(), "third"))
        assertEquals(0, authority.members().size)
    }

    @Test fun badSharedPinLocksOutAndSessionSurvivesAuthorityRecreation() {
        var clock = 1_000_000L
        val store = MemoryMembers()
        val authority = V2JoinAuthority("test-tv", store) { clock }
        assertTrue(authority.openSession())
        val session = authority.sessionId
        val pin = authority.sharedPin()
        val invitation = authority.invitation()
        repeat(5) { attempt ->
            val challenge = authority.begin("qr", session, invitation.getString("invitation_id"),
                "nonce-${attempt.toString().padStart(25, 'x')}", "source-$attempt")!!
            assertNull(authority.issue(challenge, authority.proof(challenge, "client"),
                if (pin == "000000") "000001" else "000000", "source-$attempt"))
        }
        val restarted = V2JoinAuthority("test-tv", store) { clock }
        assertTrue(restarted.isOpen())
        assertEquals(session, restarted.sessionId)
        assertEquals(pin, restarted.sharedPin())
        val fresh = restarted.invitation()
        val blocked = restarted.begin("qr", session, fresh.getString("invitation_id"),
            "a".repeat(32), "new-source")!!
        assertNull(restarted.issue(blocked, restarted.proof(blocked, "client"), pin, "new-source"))
        clock += V2JoinAuthority.INVITATION_LIFETIME_MS + 1
        val next = restarted.begin("qr", session, fresh.getString("invitation_id"),
            "b".repeat(32), "new-source")
        // Old QR rotated after ten minutes; the shared PIN itself remains valid.
        assertNull(next)
        val newInvitation = restarted.invitation()
        val ready = restarted.begin("qr", session, newInvitation.getString("invitation_id"),
            "c".repeat(32), "new-source")!!
        assertNotNull(restarted.issue(ready, restarted.proof(ready, "client"), pin, "new-source"))
        val participant = restarted.members().single().participantId
        assertTrue(restarted.closeSession())
        assertNull(restarted.find(session, participant))
        assertFalse(V2JoinAuthority("test-tv", store) { clock }.isOpen())
        assertTrue(restarted.openSession())
        assertNotEquals(session, restarted.sessionId)
        assertNull(restarted.find(session, participant))
    }

    private fun decrypt(sealed: String, challenge: V2JoinChallenge,
                        authority: V2JoinAuthority): org.json.JSONObject {
        val transcript = authority.transcript(challenge)
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(challenge.secret, "HmacSHA256"))
        val key = mac.doFinal("$transcript|credential-key".toByteArray())
        val bytes = Base64.getUrlDecoder().decode(sealed)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, SecretKeySpec(key, "AES"),
            GCMParameterSpec(128, bytes.copyOfRange(0, 12)))
        cipher.updateAAD(transcript.toByteArray())
        return org.json.JSONObject(String(cipher.doFinal(bytes.copyOfRange(12, bytes.size))))
    }
}
