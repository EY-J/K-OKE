# Phase 10.8 — Dual TV connection security review

**Status:** BLOCKED for independent six-digit-code joining. The existing secure QR path remains operational in source. No application pairing behavior or security gate has been changed.

## Requested behavior

The TV should show one expiring six-digit pairing code and live QR. A phone should join the same V2 session by scanning QR or entering only the code, with pinned WSS, bounded attempts, invitation rotation, multiple phones, and existing revocation. Normal phone UI should explain both methods. No plaintext secret exchange or unauthenticated certificate acceptance is allowed.

## Current implementation and exact blocker

- `PairingServer.v2Invitation()` adds the reachable WSS endpoint and the TV certificate SHA-256 fingerprint to a fresh ten-minute QR invitation. `V2JoinAuthority.invitation()` supplies the invitation ID and 32-byte secret. The phone's `SharedInvitation.parse` validates these fields and expiry, and `SharedSessionConnection._connect` accepts the self-signed TV certificate only when it matches the supplied QR pin.
- The TV already advertises an `_koke._tcp` endpoint by Android NSD; `TvNsdDiscovery` on Android phones can find its address and public TV/session IDs. NSD does **not** authenticate the service record or its certificate fingerprint. An attacker on the LAN could advertise a different endpoint and fingerprint.
- The displayed six-digit `Shared PIN` is a session-level value in the TV's Keystore-protected member store. It does not rotate with each ten-minute QR invitation. It is checked only **after** the phone has connected over QR-pinned WSS. `V2JoinAuthority.begin()` accepts only `method == "qr"`; `V2SessionHub` rejects code joins (`allowCodeJoin = false`); Flutter `joinCode()` deliberately throws. The ordinary connection modal exposes Scan QR, with a separate debug-only paste-QR action.
- Supplying the NSD-advertised fingerprint to the existing WSS pin callback would make the attacker-chosen fingerprint the trust anchor. Sending the PIN to such a server would reveal it. Merely rate-limiting PIN attempts would not fix this identity failure. A six-digit code cannot encode the existing 256-bit invitation secret or full certificate pin.

The design in [ADR-019](adr/ADR-019-pinned-local-v2-tls.md) and [ADR-022](adr/ADR-022-owner-opened-shared-pin-session.md) therefore intentionally pauses first-time code-only join. This is an architectural gate, not an absent button or a parser bug.

## Safe route to implementation

Independent code joining needs an authenticated bootstrap before the current QR-equivalent invitation can be delivered. One suitable protocol family is a standard password-authenticated key exchange (PAKE), such as [RFC 9383 SPAKE2+](https://www.rfc-editor.org/rfc/rfc9383.html), with key confirmation and an authenticated binding to the TV TLS fingerprint. A maintained implementation must work on both Android TV and phone, and the bootstrap must bind the active invitation ID/expiry, rate-limit online guesses, and then hand the phone the existing invitation information for **normal pinned-WSS V2 joining**. The TV's displayed code would need to rotate and expire with that invitation; the current session-level Shared PIN cannot simply be relabeled without changing its lifetime. A separate user-verified full certificate fingerprint comparison is another secure identity bootstrap, but adds an explicit human verification step.

The [Bouncy Castle J-PAKE API](https://downloads.bouncycastle.org/lts-java/docs/bccore-lts8on-2.73.11-javadoc/org/bouncycastle/crypto/agreement/jpake/JPAKEParticipant.html) shows an established Java PAKE primitive. Its suitability for both Android builds, dependency availability, wire format, transcript binding, and emulator networking must be validated before use. Implementing ad hoc HMAC with the six-digit code or trusting NSD metadata would be an insecure workaround.

## Scope and verification

Files inspected: `PairingServer.kt`, `V2JoinAuthority.kt`, `V2SessionHub.kt`, `TvNsdAdvertiser.kt`, `TvNsdDiscovery.kt`, `shared_session.dart`, `connection_modal.dart`, `MainActivity.kt`, ADR-019 and ADR-022. No application source, tests, manifests, dependencies or APKs were changed in this investigation. QR joining, persistent participant credentials, session PIN/lockout and V2 authority remain as before. Independent code join, code rotation/expiry, and new tutorial UI are **not implemented or tested**; the Phase 10.8 definition of done is not met.

## Baseline checks and next implementation gate

- `flutter test --no-pub --reporter compact`: 81 passed. `flutter analyze --no-pub`: no issues. `gradlew.bat testDebugUnitTest --console=plain`: successful, with the test task up-to-date; this does not constitute a fresh execution of the TV tests.
- No key-safe APK build was run because no application source changed. Neither APK was installed. No emulator or physical-device join was tested for this phase.
- To complete the requested code-only join without another user-visible identity step, select and validate a maintained PAKE implementation for both Android runtimes, authenticate a short-lived bootstrap channel using the invitation-scoped code, bind the resulting invitation to the TV certificate pin, and reuse the existing pinned-WSS QR join. Test wrong-code lockout, expiry, rotation, concurrent phones, certificate spoofing and QR regression before enabling the new UI. The current Shared PIN must not be sent to an NSD-discovered endpoint before that identity check succeeds.
