# V2 shared-session QR lifetime adjustment

**Status (2026-11-23): Implemented and built; live installation and device acceptance pending.**

## Previous setting and lifecycle

`V2JoinAuthority.rotate()` set `expires_at_ms` to the TV clock plus `120_000` ms. The TV UI separately displayed “QR expires in 2 minutes.” `PairingServer.v2Invitation()` serialized the TV's expiry into the certificate-pinned WSS QR. The phone's `SharedInvitation.parse()` checked that timestamp. The TV checked the same expiry during `begin()` and `issue()`, and rotation changed the invitation ID/token so an old QR or pending challenge could not be reused. The TV's status refresh calls `v2Invitation()`, which rotates an expired QR. There was no separate visible countdown.

## Change

One TV constant, `V2JoinAuthority.INVITATION_LIFETIME_MS = 600_000L`, now controls QR generation and the TV's “10 minutes” label. The TV's existing authoritative expiry and rotation checks continue to reject an old invitation at the exact expiration instant. Reading/scanning an invitation does not refresh its timestamp; only explicit rotation or expiry creates a new invitation. The phone still uses the supplied `expires_at_ms` rather than a local ten-minute timer. It now also checks expiry immediately before Join, so a QR that expires while the user enters the PIN fails locally before network use.

The six-digit shared PIN, HMAC proof, individual participant credentials, Keystore/certificate pinning, owner activation, V2 session and member lifetimes, queue authority, and playback revisions were not changed.

## Changed files

- `tv_app/app/src/main/java/com/koke/tv/V2JoinAuthority.kt` — centralized 600,000 ms lifetime.
- `tv_app/app/src/main/java/com/koke/tv/MainActivity.kt` — derives the visible minute count from that constant.
- `mobile_app/lib/feasibility/shared_session.dart` — deterministic expiry predicate and immediate pre-Join check; normal QR parsing still uses the supplied timestamp.
- `tv_app/app/src/test/java/com/koke/tv/V2JoinAuthorityTest.kt` — exact boundary, unchanged expiry on read, rotation, pending challenge, PIN and proof checks.
- `mobile_app/test/shared_session_test.dart` — deterministic timestamp boundary and delayed Join tests; existing PIN and certificate tests retained.
- `docs/05-API-AND-COMMUNICATION.md`, `docs/55-SHARED-SESSION-PIN-JOINING.md`, `docs/47-SECURE-QR-AND-SESSION-CODE-JOINING.md`, `docs/adr/ADR-016-high-entropy-shared-session-invitations.md`, `docs/adr/ADR-022-owner-opened-shared-pin-session.md`, `PROJECT_STATUS.md`, `CHANGELOG.md`, and this report — current contract and historical two-minute context.

## Verification actually run

| Check | Result |
| --- | --- |
| TV `V2JoinAuthorityTest` | PASS: 5 tests, 0 failures/errors |
| Focused phone `shared_session_test.dart` | PASS: 21 tests |
| Full Flutter suite | PASS: 57 tests |
| Flutter analysis | PASS: no issues |
| TV key-safe debug build | PASS: `tools/build-tv-with-youtube.ps1` |
| Phone key-safe debug build | PASS: `tools/build-mobile-with-youtube.ps1` |
| Installed TV/phone QR join after ten minutes | NOT TESTED; APKs were not installed |

Debug artifacts:

- TV: `tv_app/app/build/outputs/apk/debug/app-debug.apk`, SHA-256 `8EBA44824A80811BC5C8284D9C095666EBF82C146290EA548057DD41CC095F3E`.
- Phone: `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`, SHA-256 `AF285317129885143DF9BBCE54A86693B339BD9ADB9096358DC35CA2786F7A15`.

No APK was installed and no application data was cleared. The deterministic tests establish the expiration contract in source; actual emulator or physical-TV pairing with these exact APKs remains a separate acceptance check.
