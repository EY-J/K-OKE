package com.koke.tv

import org.junit.Assert.*
import org.junit.Test

class TvV2DebugWriteGateTest {
    private fun enabled(debug: Boolean = true, requested: Boolean = true,
                        v1: Boolean = true, tls: Boolean = true,
                        eligibility: Boolean = true, key: Boolean = true) =
        TvV2DebugWriteGate.enabled(debug, requested, v1, tls, eligibility, key)

    @Test fun disabledByDefaultAndV1RemainsAvailable() {
        assertFalse(enabled(requested = false))
        assertEquals("foundation_read_only", TvV2DebugWriteGate.mode(false))
    }

    @Test fun explicitDebugRequestRequiresAllSecurityPrerequisites() {
        assertTrue(enabled())
        assertEquals("tv_authoritative", TvV2DebugWriteGate.mode(true))
        assertFalse(enabled(v1 = false))
        assertFalse(enabled(tls = false))
        assertFalse(enabled(eligibility = false))
        assertFalse(enabled(key = false))
    }

    @Test fun releaseCannotEnableTestWritesEvenIfRequested() {
        assertFalse(enabled(debug = false))
        assertEquals("foundation_read_only", TvV2DebugWriteGate.mode(enabled(debug = false)))
    }
}
