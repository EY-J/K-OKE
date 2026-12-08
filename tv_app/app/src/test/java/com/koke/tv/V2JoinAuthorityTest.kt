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
        val expired = LinkedHashSet<String>()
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
        override fun expiredSessionIds(): Set<String> = expired.toSet()
        override fun rotateExpiredSession(access: V2SharedAccess, expiredId: String) {
            require(id == expiredId)
            expired.add(expiredId)
            replaceSession(access)
        }
    }

    @Test fun sessionIdleBoundaryIsSharedAcrossPhonesAndSurvivesRestart() {
        var clock = 1_000_000L
        val store = MemoryMembers()
        val authority = V2JoinAuthority("test-tv", store) { clock }
        assertTrue(authority.openFreshSession())
        assertEquals(clock, store.current!!.lastActivityMs)
        clock += V2JoinAuthority.SESSION_IDLE_LIMIT_MS - 1
        authority.invitation() // Automatic QR maintenance is not activity.
        assertTrue(authority.rotateInvitationAndPin())
        assertFalse(authority.shouldExpire(false))
        clock += 1
        assertTrue(authority.shouldExpire(false))
        assertFalse(authority.shouldExpire(true)) // Genuine playback holds the session.
        assertFalse(authority.noteMeaningfulActivity()) // A late Phone action cannot renew it.
        assertTrue(authority.noteMeaningfulActivity(playing = true)) // Playback stop.
        assertFalse(authority.shouldExpire(false))
        clock += V2JoinAuthority.SESSION_IDLE_LIMIT_MS - 100
        assertTrue(authority.noteMeaningfulActivity()) // Phone B resets the same clock.
        val restored = V2JoinAuthority("test-tv", store) { clock }
        assertFalse(restored.shouldExpire(false))
        clock += V2JoinAuthority.SESSION_IDLE_LIMIT_MS - 1
        assertFalse(restored.shouldExpire(false))
        clock += 1
        assertTrue(restored.shouldExpire(false))
        clock += 1
        assertTrue(restored.shouldExpire(false))
        assertFalse(restored.noteMeaningfulActivity())
        assertEquals(86_400_000L, V2JoinAuthority.SESSION_IDLE_LIMIT_MS)
    }

    @Test fun expiryRotatesSessionAndInvalidatesOldMembersAndQr() {
        var clock = 2_000_000L
        val store = MemoryMembers()
        val authority = V2JoinAuthority("test-tv", store) { clock }
        assertTrue(authority.openSession())
        val oldSession = authority.sessionId
        val oldPin = authority.sharedPin()
        val oldQr = authority.invitation().getString("invitation_id")
        store.saveMember(V2Member(oldSession, "phone-a", ByteArray(32), 1, 1, Long.MAX_VALUE))
        store.saveMember(V2Member(oldSession, "phone-b", ByteArray(32), 1, 1, Long.MAX_VALUE))
        clock += V2JoinAuthority.SESSION_IDLE_LIMIT_MS
        assertTrue(authority.expireAndOpenFreshSession())
        assertNotEquals(oldSession, authority.sessionId)
        assertNotEquals(oldPin, authority.sharedPin())
        assertNotEquals(oldQr, authority.invitation().getString("invitation_id"))
        assertTrue(authority.wasExpired(oldSession))
        assertTrue(store.members().isEmpty())
        assertNull(authority.find(oldSession, "phone-a"))
        assertNull(authority.find(oldSession, "phone-b"))
        assertNull(authority.begin("qr", oldSession, oldQr, "a".repeat(32), "old"))
        assertTrue(V2JoinAuthority("test-tv", store) { clock }.wasExpired(oldSession))
    }

    @Test fun clockRollbackAndUnreadableStateNeverCausePrematureExpiry() {
        var clock = 5_000_000L
        val store = MemoryMembers()
        val authority = V2JoinAuthority("test-tv", store) { clock }
        assertTrue(authority.openSession())
        clock -= 100_000
        assertFalse(authority.shouldExpire(false))
        assertTrue(authority.noteMeaningfulActivity())
        assertEquals(5_000_000L, store.current!!.lastActivityMs)
        val unreadable = MemoryMembers().apply { id = "s".repeat(32); unreadable = true }
        assertFalse(V2JoinAuthority("test-tv", unreadable) { clock }.shouldExpire(false))
    }

    @Test fun onlyFreshStoreAutoOpensAndClosedOrUnreadableStoreStaysClosed() {
        val fresh = MemoryMembers()
        val first = V2JoinAuthority("test-tv", fresh)
        assertTrue(first.openFreshSession())
        assertTrue(first.isOpen())
        assertTrue(Regex("^[0-9]{6}$").matches(first.sharedPin()))
        assertFalse(V2JoinAuthority("test-tv", fresh).openFreshSession())
        assertTrue(first.closeSession())
        val closed = V2JoinAuthority("test-tv", fresh)
        assertFalse(closed.openFreshSession())
        assertTrue(closed.reopenClosedSession())
        assertTrue(closed.isOpen())
        assertFalse(closed.reopenClosedSession())
        val unreadable = MemoryMembers().apply { this.unreadable = true }
        val blocked = V2JoinAuthority("test-tv", unreadable)
        assertFalse(blocked.openFreshSession())
        assertFalse(blocked.reopenClosedSession())
    }

    @Test fun reopeningClosedSessionRotatesGuestCredentialsWithoutOwnerPin() {
        val store = MemoryMembers()
        val first = V2JoinAuthority("test-tv", store)
        assertTrue(first.openFreshSession())
        val oldSession = first.sessionId
        val oldQr = first.invitation().getString("invitation_id")
        store.saveMember(V2Member(oldSession, "phone-a", ByteArray(32), 1, 1, Long.MAX_VALUE))
        assertTrue(first.closeSession())
        val reopened = V2JoinAuthority("test-tv", store)
        assertTrue(reopened.reopenClosedSession())
        assertNotEquals(oldSession, reopened.sessionId)
        assertNotEquals(oldQr, reopened.invitation().getString("invitation_id"))
        assertTrue(Regex("^[0-9]{6}$").matches(reopened.sharedPin()))
        assertTrue(reopened.members().isEmpty())
        assertNull(reopened.find(oldSession, "phone-a"))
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

    @Test fun newInvitationRotatesGuestPinAndQrButKeepsExistingMember() {
        val store = MemoryMembers()
        val authority = V2JoinAuthority("test-tv", store)
        assertTrue(authority.openFreshSession())
        val session = authority.sessionId
        val member = V2Member(session, "phone-a", ByteArray(32), 1, 1, Long.MAX_VALUE)
        store.saveMember(member)
        val originalPin = authority.sharedPin()
        val originalQr = authority.invitation().getString("invitation_id")
        val pending = authority.begin("qr", session, originalQr,
            "a".repeat(32), "first")!!

        assertTrue(authority.rotateInvitationAndPin())
        val nextPin = authority.sharedPin()
        val nextQr = authority.invitation().getString("invitation_id")
        assertNotEquals(originalPin, nextPin)
        assertNotEquals(originalQr, nextQr)
        assertEquals(session, authority.sessionId)
        assertNotNull(authority.find(session, member.participantId))
        assertNull(authority.issue(pending, authority.proof(pending, "client"),
            originalPin, "first"))
        assertNull(authority.begin("qr", session, originalQr,
            "b".repeat(32), "second"))
        val wrongPin = authority.begin("qr", session, nextQr,
            "c".repeat(32), "third")!!
        assertNull(authority.issue(wrongPin, authority.proof(wrongPin, "client"),
            originalPin, "third"))
        val valid = authority.begin("qr", session, nextQr,
            "d".repeat(32), "fourth")!!
        assertNotNull(authority.issue(valid, authority.proof(valid, "client"),
            nextPin, "fourth"))
        assertEquals(nextPin, V2JoinAuthority("test-tv", store).sharedPin())
    }

    @Test fun sharedSessionQrAndPinIssueDistinctGuestCredentialsAndRevocation() {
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
