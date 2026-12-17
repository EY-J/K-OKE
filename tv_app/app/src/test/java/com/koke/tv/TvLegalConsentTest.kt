package com.koke.tv

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TvLegalConsentTest {
    @Test fun freshAndOldVersionsRequireAgreement() {
        assertFalse(tvLegalAcceptedVersion(null))
        assertFalse(tvLegalAcceptedVersion("2026-12-15"))
        assertTrue(tvLegalAcceptedVersion(TV_LEGAL_VERSION))
    }

    @Test fun uncheckedOrMissingDocumentsCannotContinue() {
        assertFalse(tvLegalCanContinue(false, true, true))
        assertFalse(tvLegalCanContinue(true, false, true))
        assertFalse(tvLegalCanContinue(true, true, false))
        assertTrue(tvLegalCanContinue(true, true, true))
    }
}
