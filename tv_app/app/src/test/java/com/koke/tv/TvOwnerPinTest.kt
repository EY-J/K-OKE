package com.koke.tv

import org.junit.Assert.*
import org.junit.Test

class TvOwnerPinTest {
    private class MemoryStore : TvOwnerPinPersistence {
        var bytes: ByteArray? = null
        var keyExists = false
        var failWrite = false
        override fun hasKey() = keyExists
        override fun read() = bytes?.copyOf()
        override fun write(bytes: ByteArray) {
            if (failWrite) error("Storage unavailable")
            keyExists = true
            this.bytes = bytes.copyOf()
        }
    }
    private fun pin() = "80472619".toCharArray()
    private fun wrong() = "91736482".toCharArray()

    @Test fun localEnrollmentIsOneTimeAndParticipantCannotGrantReview() {
        val file = MemoryStore()
        val owner = TvOwnerPin(file, { 1_700_000_000_000L })
        assertEquals("not_enrolled", owner.enrollmentState())
        assertFalse(owner.isAuthorized("tv-owner"))
        assertFalse(owner.enroll(pin(), wrong()))
        assertTrue(owner.enroll(pin(), pin()))
        assertEquals("enrolled", owner.enrollmentState())
        assertFalse(owner.enroll(wrong(), wrong()))
        assertFalse(owner.isAuthorized("participant"))
        assertEquals(true, owner.withPin(pin()) {
            owner.isAuthorized("tv-owner") && !owner.isAuthorized("participant")
        })
        assertFalse(owner.isAuthorized("tv-owner"))
        assertEquals("enrolled", TvOwnerPin(file, { 1_700_000_000_000L }).enrollmentState())
    }

    @Test fun failedAttemptsPersistAndLockAcrossRestart() {
        val file = MemoryStore()
        var time = 1_700_000_000_000L
        val owner = TvOwnerPin(file, { time })
        assertTrue(owner.enroll(pin(), pin()))
        repeat(4) { assertNull(owner.withPin(wrong()) { true }) }
        val restarted = TvOwnerPin(file, { time })
        assertNull(restarted.withPin(wrong()) { true })
        assertEquals("locked", restarted.enrollmentState())
        assertNull(restarted.withPin(pin()) { true })
        time += 300_001L
        assertEquals(true, TvOwnerPin(file, { time }).withPin(pin()) { true })
        assertEquals("enrolled", TvOwnerPin(file, { time }).enrollmentState())
    }

    @Test fun lostVerifierWithExistingKeyAndCorruptStateFailClosed() {
        val file = MemoryStore()
        assertTrue(TvOwnerPin(file).enroll(pin(), pin()))
        file.bytes = null
        assertEquals("unavailable", TvOwnerPin(file).enrollmentState())
        assertFalse(TvOwnerPin(file).enroll(pin(), pin()))
        file.bytes = byteArrayOf(1, 2, 3)
        assertEquals("unavailable", TvOwnerPin(file).enrollmentState())
    }

    @Test fun ownerPinAuthorizesRegistryReviewOnlyInsideLocalOperation() {
        val ownerFile = MemoryStore()
        val owner = TvOwnerPin(ownerFile, { 1_700_000_000_000L })
        assertTrue(owner.enroll(pin(), pin()))
        val registryFile = object : TvEligibilityPersistence {
            var bytes: ByteArray? = null
            override fun read() = bytes
            override fun write(bytes: ByteArray) { this.bytes = bytes.copyOf() }
        }
        val time = 1_700_000_000_000L
        val id = "aS2mCY0o12k"
        val registry = TvKaraokeRegistry(registryFile, owner,
            TvAvailabilityVerifier { TvAvailabilityCheck(it, time, true, true) }) { time }
        val review = TvReviewSubmission(id, "Reviewed karaoke", "", "", "tv-owner",
            "Human reviewed backing and picture", true, true, true, true)
        assertFalse(registry.approve(review))
        assertNull(owner.withPin(wrong()) { registry.approve(review) })
        assertEquals(true, owner.withPin(pin()) { registry.approve(review) })
        assertNotNull(registry.resolve(id))
        assertFalse(registry.revoke(id, "tv-owner", "Withdrawn"))
        assertEquals(true, owner.withPin(pin()) { registry.revoke(id, "tv-owner", "Withdrawn") })
        val reloaded = TvKaraokeRegistry(registryFile, owner,
            TvAvailabilityVerifier { TvAvailabilityCheck(it, time, true, true) }) { time }
        assertNull(reloaded.resolve(id))
        assertEquals(listOf("approved", "revoked"), reloaded.events(id).map { it.action })
    }

    @Test fun failedAttemptPersistenceFailureDeniesEvenCorrectPin() {
        val file = MemoryStore()
        val owner = TvOwnerPin(file)
        assertTrue(owner.enroll(pin(), pin()))
        file.failWrite = true
        assertNull(owner.withPin(pin()) { true })
        assertEquals("unavailable", owner.enrollmentState())
    }
}
