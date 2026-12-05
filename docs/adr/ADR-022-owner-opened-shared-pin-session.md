# ADR-022 — owner-opened shared-PIN V2 session

**Status:** Accepted for Phase 8H.2 foundation (2026-11-21). Supersedes ADR-016's per-invitation manual joining code and fixed session lifetime; retains its individual participant credentials. Refines ADR-019's QR-pinned WSS join. Production V2 queue and playback writes remain disabled.

## Context

The TV now has a local owner PIN, but V2 joining previously granted a credential from a short-lived QR token alone. The owner wants to open one session locally and display one six-digit participant PIN that all phones can use. A six-digit value cannot safely establish a TV's TLS identity or serve as a long-term participant credential.

## Decision

- The owner enters the existing private owner PIN on the TV to open or end a session. No V2 network message invokes either operation. Opening generates a fresh opaque session ID and a cryptographically random six-digit participant PIN. The owner PIN is never included in the QR or sent to a phone.
- Keep QR as the first-join identity bootstrap: it supplies the WSS endpoint, TV/session identity, short-lived invitation token, and exact certificate pin. The phone verifies the TLS certificate pin and the invitation proof, then submits the participant PIN over that pinned WSS channel. QR possession alone does not issue membership.
- Store the participant PIN's salted PBKDF2-HMAC-SHA256 verifier, persistent failed-attempt count and temporary lockout, plus the PIN itself to redisplay it, inside the TV's existing Keystore AES-GCM encrypted atomic member store. Each PIN attempt is persisted before comparison. Five attempts lock joining for five minutes. The short-lived QR retains per-source and per-invitation limits.
- Issue each successful join a distinct random 256-bit member secret and ID. Store member validation state on the TV and the sealed credential in phone platform-secure storage. Resume authenticates with the individual secret and checks the saved TV certificate pin; it does not request the shared PIN again. Membership expires when the owner ends the session or revokes the member, not after a fixed 30-day interval.
- End session atomically closes its access record and drops its member validation state, then notifies and disconnects connected phones. Opening the next session creates a different ID, so an old credential cannot resume. Keep the V1 authority and all V2 production mutation gates unchanged.
- Pause first-time manual PIN-only joining. NSD and a typed PIN cannot authenticate the TV certificate. A future trusted identity bootstrap may permit it without relaxing pinning.

## Alternatives

Using the six-digit PIN as an HMAC key would permit offline guessing of captured proofs. Treating the QR token as sufficient would bypass the owner-issued PIN. Trusting NSD for a manual WSS endpoint would allow an impostor TV. Requiring the owner PIN for every phone would unnecessarily expose an administrative secret.

## Consequences

TV app restart retains active session and member validation state; the QR invitation itself rotates after ten minutes (600,000 ms, extended from two minutes on 2026-11-23). The participant PIN remains visible on the TV until the owner ends the session. Possession of both a current QR and PIN is sufficient to join as an ordinary participant, so the owner should limit who can view the TV joining screen. The PIN is not reviewer authority. Physical-device Keystore behavior, live emulator QR+PIN joining, and multi-phone networking still require verification. This is a read-only V2 foundation, not the V1-to-V2 queue cutover.
