package com.koke.tv

import org.junit.Assert.*
import org.junit.Test

class TvSessionAuthorityTest {
    private class MemoryStore : TvAuthorityPersistence {
        var bytes: ByteArray? = null
        var failWrite = false
        var marker = false
        override fun read() = bytes?.copyOf()
        override fun hasActivationMarker() = marker
        override fun write(bytes: ByteArray) {
            marker = true
            if (failWrite) throw IllegalStateException("unavailable")
            this.bytes = bytes.copyOf()
        }
    }

    private val ready = TvCutoverReadiness(true, true, true, true, true)

    @Test fun missingPrerequisitesKeepV1AsOnlyAuthority() {
        val store = MemoryStore()
        val authority = TvSessionAuthority(store)
        assertFalse(authority.activateV2(ready.copy(tvApiKeyConfigured = false)))
        assertFalse(authority.activateV2(ready.copy(independentVideoVerifierReady = false)))
        assertFalse(authority.activateV2(ready.copy(sessionOpen = false)))
        assertFalse(authority.activateV2(ready.copy(pinnedWssReady = false)))
        assertFalse(authority.activateV2(ready.copy(v1ControllerDisconnected = false)))
        assertTrue(authority.allowsV1Mutation())
        assertFalse(authority.allowsV2Mutation())
        assertNull(store.bytes)
    }

    @Test fun activatedModePersistsAndNeverFallsBackToV1() {
        val store = MemoryStore()
        val authority = TvSessionAuthority(store)
        assertTrue(authority.activateV2(ready))
        assertFalse(authority.allowsV1Mutation())
        assertTrue(authority.allowsV2Mutation())
        val restored = TvSessionAuthority(store)
        assertFalse(restored.allowsV1Mutation())
        assertTrue(restored.allowsV2Mutation())
    }

    @Test fun corruptOrUnwritableAuthorityStateFailsClosed() {
        val store = MemoryStore().apply { failWrite = true }
        val authority = TvSessionAuthority(store)
        assertFalse(authority.activateV2(ready))
        assertTrue(authority.isBlocked())
        assertTrue(TvSessionAuthority(store).isBlocked()) // Missing file with activation marker.
        store.bytes = "corrupt".toByteArray()
        val blocked = TvSessionAuthority(store)
        assertTrue(blocked.isBlocked())
        assertFalse(blocked.allowsV1Mutation())
        assertFalse(blocked.allowsV2Mutation())
        assertFalse(blocked.activateV2(ready))
    }
}
