package com.koke.tv

internal const val TV_LEGAL_VERSION = "2026-12-15"

internal fun tvLegalAcceptedVersion(savedVersion: String?): Boolean =
    savedVersion == TV_LEGAL_VERSION

internal fun tvLegalCanContinue(agreed: Boolean, privacyAvailable: Boolean,
    termsAvailable: Boolean): Boolean = agreed && privacyAvailable && termsAvailable
