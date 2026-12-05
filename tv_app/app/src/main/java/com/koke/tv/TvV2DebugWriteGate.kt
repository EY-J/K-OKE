package com.koke.tv

/** Build-only development gate. It never changes the persistent V1/V2 authority latch. */
internal object TvV2DebugWriteGate {
    fun enabled(debugBuild: Boolean, explicitlyRequested: Boolean, v1Authority: Boolean,
                tlsIdentityReady: Boolean, tvEligibilityReady: Boolean,
                tvApiKeyConfigured: Boolean): Boolean =
        debugBuild && explicitlyRequested && v1Authority && tlsIdentityReady &&
            tvEligibilityReady && tvApiKeyConfigured

    fun mode(testWritesActive: Boolean): String =
        if (testWritesActive) "tv_authoritative" else "foundation_read_only"
}
