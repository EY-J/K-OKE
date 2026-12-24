# ADR-019 — pinned local TLS for V2

**Status:** Accepted for the Phase 8F QR transport implementation (2026-11-21); phone-app V2 join, manual-code identity binding and physical-device verification remain open. Supersedes the plaintext transport and manual-code availability portions of [ADR-016](ADR-016-high-entropy-shared-session-invitations.md).

**Phase 8J.14 current use:** Pinned WSS is the sole active transport under [ADR-025](ADR-025-v2-only-session-and-v1-retirement.md). The V1 plaintext listener is retired. Manual PIN-only join remains unavailable because identity binding is not established by a code alone.

## Context

ADR-016 through ADR-018 leave V2 on plaintext WebSocket, so participant proofs and later session traffic lack transport confidentiality. The existing port 8765 must remain available to the working V1 phone. A LAN TV has no stable public DNS name or public CA certificate. A manual code discovered through unauthenticated NSD cannot by itself identify a TLS certificate.

## Decision

- Keep V1 on `ws://` port 8765. Serve V2 only through a separate `wss://` listener on port 8766. Reject V2 frames received on the V1 listener before they reach the V2 hub.
- Generate one persistent P-256 EC server key in Android Keystore and use its self-signed X.509 certificate with platform TLS. The private key is never exported. Allow TLS 1.3 and forward-secret ECDHE_ECDSA suites. The TV QR carries the exact certificate SHA-256 fingerprint and WSS endpoint. The phone accepts the local certificate only when the full DER fingerprint matches the QR pin and the certificate is within its validity dates; reconnect uses the saved pin.
- Store the endpoint and pin with each participant credential in the phone's Keystore-encrypted file. A saved plaintext V2 credential is not used for a new connection and is retained only until the user securely rejoins through a fresh QR. Certificate mismatch fails closed and requires that secure rejoin. No automatic certificate rotation occurs.
- Disable manual-code joining until its code exchange can authenticate the TLS identity without an unauthenticated bootstrap. NSD remains discovery only. No production V2 queue or playback writes are enabled.

## Consequences

QR is the supported secure join route for now. Existing V1 remains unaffected. Cert expiry or key loss makes V2 unavailable rather than silently replacing identity; a complete TV-local identity reset and member revocation flow still needs implementation and review. A signing-only RSA prototype failed a live Android TLS handshake because Conscrypt attempted an unsupported RSA private operation; the EC identity succeeded on the TV emulator. Actual phone-app V2 joining, physical TV and iOS remain unverified. The TV-side karaoke eligibility and V1-to-V2 cutover gates remain open. See the [Phase 8F evidence](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/50-SECURE-V2-WEBSOCKET-TRANSPORT.md).
