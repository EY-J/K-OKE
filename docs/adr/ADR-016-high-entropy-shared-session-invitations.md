# ADR-016 — high-entropy shared-session invitations

**Status:** Accepted for the Phase 8C credential and invitation prototype (2026-11-21). Its plaintext V2 transport and manual-code joining availability are superseded by [ADR-019](ADR-019-pinned-local-v2-tls.md). Its per-invitation manual code and fixed session lifetime are superseded by [ADR-022](ADR-022-owner-opened-shared-pin-session.md). V2 now requires owner-opened QR-pinned WSS plus the shared participant PIN; manual PIN-only joining is paused.

**Invitation-lifetime amendment (2026-11-23):** The current owner-opened V2 QR lifetime is ten minutes (600,000 ms), replacing the historical two-minute value in the Phase 8C decision below. Expiry and rotation enforcement remain TV-authoritative; the shared PIN, individual member lifetime and session lifetime are unchanged. See [ADR-022](ADR-022-owner-opened-shared-pin-session.md).

## Context

[ADR-015](ADR-015-tv-coordinated-multi-device-session.md) establishes individual V2 participants. The [Phase 8A plan](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/45-MULTI-DEVICE-ARCHITECTURE-AND-PROTOCOL-PLAN.md) proposed a short human code with a reviewed PAKE or equivalent authenticated exchange. A short code must not be used as a raw HMAC key because intercepted challenges would permit offline guessing. The existing local socket is plaintext.

## Decision

- The TV creates one persistent shared-session ID. Each two-minute invitation has a fresh 256-bit QR token and an independent random 20-character code drawn from a 32-symbol alphabet (100 bits). The invitation ID changes on rotation. Neither invitation contains a permanent participant secret.
- The phone and TV authenticate a join transcript bound to TV ID, session ID, method, invitation ID, and two fresh nonces with HMAC-SHA256. The TV issues a separate random 256-bit credential and participant ID per successful join. It seals the credential with AES-256-GCM under a transcript-derived key before sending it.
- The TV limits failed attempts to five per source and 20 globally per invitation, caps concurrent challenges and issuances, expires invitations after two minutes, invalidates pending challenges on rotation, and makes each challenge one-use.
- Android Keystore-encrypted no-backup storage retains participant credentials on each device; individual revocation and expiry are checked on resume and authenticated messages. V2 still grants read-only presence and snapshots. V1 remains the only queue and playback authority.
- The code's 100-bit entropy permits this prototype's challenge/proof design without an eight-character PAKE. This replaces the **proposed eight-character code/PAKE detail** in the Phase 8A plan. It does not assert that the custom exchange or plaintext V2 traffic has completed a production security review.

## Alternatives

A short code with a vetted PAKE is easier to type, but no maintained integration was validated for the current Android and Flutter clients. Sending a short code as a plaintext password or using it directly in HMAC would enable offline guessing. Reusing the V1 shared secret would prevent individual revocation. A cloud join service would add unnecessary infrastructure.

## Consequences

The manual code is long and must be entered exactly. Android NSD is a convenience, with a local-address fallback when multicast discovery fails. The authenticated join prevents a passive listener from learning a participant credential, but the general V2 WebSocket remains plaintext and an active network intermediary can disrupt or relay traffic. Production deployment needs a reviewed transport identity/encryption design and security assessment before V2 carries private data or shared playback commands. Replay/sequence state is in memory until Phase 8D. Physical devices and iOS joining are unverified.
