package com.koke.tv

internal const val TV_LEGAL_VERSION = "2026-12-17"
internal const val TV_LEGAL_CONTACT = "ajleal27@gmail.com"

internal fun tvLegalAcceptedVersion(savedVersion: String?): Boolean =
    savedVersion == TV_LEGAL_VERSION

internal fun tvLegalCanContinue(agreed: Boolean, privacyAvailable: Boolean,
    termsAvailable: Boolean): Boolean = agreed && privacyAvailable && termsAvailable
