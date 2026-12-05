# Phase 8C — secure QR and session-code joining

**Status (2026-11-21): implemented for a read-only V2 prototype.** One phone emulator joined by the displayed manual code. TV JVM tests exercised three independent joined socket clients. Live QR scanning, three physical phones, iOS, and production transport security remain unverified. V1 remains the only queue and playback authority; Phase 8D has not begun.

**Historical lifetime:** This Phase 8C report records the then-current two-minute invitation. The current owner-opened V2 QR lasts ten minutes (600,000 ms) as of 2026-11-23; its server expiry, rotation and PIN requirements remain enforced. Later V2 architecture reports supersede the other historical runtime details below.

## Architecture and join flow

The existing `PairingServer` listener pins each socket to protocol 1 or 2. Its V1 pairing, SQLite phone queue, YouTube search, official IFrame player and playback commands are unchanged. The TV keeps a separate persistent V2 shared-session ID and individual participant records. A two-minute invitation displays both a QR code and a 20-character manual code. QR contains the protocol version, TV and session IDs, endpoint, invitation ID, expiry and a random 256-bit token. A new invitation invalidates pending join challenges. The code is 100 bits of random material and is never a permanent credential.

`JOIN_SESSION` supplies the method, invitation ID and client nonce but never the QR token or code. The TV returns its nonce and HMAC proof bound to TV/session/method/invitation and both nonces. The phone verifies that proof, returns its own HMAC proof, and receives an individual 256-bit participant secret encrypted with AES-256-GCM under a transcript-derived key. The TV commits the encrypted member record before sending the grant. Each challenge is one-use and lasts at most ten seconds. The TV limits failed joins to five per source and 20 per invitation, at most 16 pending joins and 16 issued credentials per invitation, and caps open sockets at 32. Rotation resets the per-invitation counters.

The TV stores its session ID, member secrets, creation/last-seen times, expiry and revocation state in an Android Keystore-encrypted `AtomicFile` under no-backup storage. The Android phone uses a separate Keystore-encrypted no-backup file for its V2 credential. On reconnect, V2 uses a one-use HMAC resume challenge. Expired or revoked credentials are rejected. A participant can leave and revoke its own credential; the TV can revoke a selected member, closing that member's socket. Participant joined, disconnected, reconnected, left and revoked events are broadcast to remaining V2 clients. V2 queue and playback mutations still receive `shared_mutations_not_available_until_8d`.

Android NSD advertises `_koke._tcp.` with TV and session IDs; the phone browses for five seconds. A local WebSocket address plus the code is the fallback when multicast is unavailable. On the two isolated Android emulators NSD returned no TV, so the manual-code test used the existing `adb forward tcp:18765 tcp:8765` and `ws://10.0.2.2:18765`. The code proof authenticates the selected TV/session; service discovery alone does not authenticate it. The phone has a development-only QR-paste input for camera-free emulator checks. Release builds present the camera scanner and code entry.

See [ADR-016](adr/ADR-016-high-entropy-shared-session-invitations.md) for the decision to use a 100-bit code in place of the proposed short-code PAKE. The join credential is protected, but general V2 socket traffic is **not encrypted**. The exchange needs independent security review and an authenticated encrypted transport before production multi-user controls or sensitive session data. This implementation does not claim complete production security.

## Test evidence

| Check | Result and scope |
| --- | --- |
| Manual code join on installed TV `emulator-5554` and phone `emulator-5556` | **PASS.** Phone showed `Status: joined · Connected phones: 1`; TV displayed `Connected: 1`. NSD returned no emulator service, so the address fallback was used. The displayed code was entered without printing it. |
| QR join through real camera or camera-free input | **NOT TESTED** on installed emulators after the final build. QR payload parsing has two passing Flutter unit tests. |
| Three distinct participants and secrets on one TV | **PASS in JVM loopback socket test only.** Three test clients joined using QR/code proofs, received unique participant IDs and secrets, and coexisted. These were not three installed phones. |
| One participant leaves; another is revoked; remaining participant stays connected | **PASS in JVM loopback socket test.** The remaining client continued heartbeat. |
| Invitation expiry, rotation, failed proof and rate limit | **PASS in TV authority unit tests.** QR/token size, encrypted grants and distinct credentials were also asserted. Live two-minute expiry was not repeated on emulators. |
| Unknown, expired or revoked V2 resume; duplicate and stale commands | **PASS in existing JVM socket tests.** Durable replay records across TV process death are not implemented. |
| Saved V2 credential reconnect after phone/TV process restart | **NOT TESTED live in this Phase 8C run.** Android secure storage and resume path are implemented; the pre-existing V1 phone was observed connected after APK installation. |
| V1 pairing and playback regression | **PARTIAL.** The phone's installed app showed its V1 connection restored and the TV showed the phone connected. Search, queue, YouTube picture and audible playback were not re-exercised after the Phase 8C install. Phase 8B contains the last broader regression evidence. |
| Flutter analysis | **PASS** after the final import fix: `flutter analyze --no-pub` reported no issues. |
| Flutter tests | **PASS** for 75 pre-existing tests before the final new test; the two new QR parser tests passed independently with `flutter test test/shared_session_test.dart --no-pub`. A final full-suite rerun was skipped at the user's request to limit testing. |
| TV tests and debug build | **PASS:** `:app:testDebugUnitTest :app:assembleDebug` exited 0 after adding the three-client join test. |
| Mobile debug build and data-preserving installation | **PASS** before the last test-only import change: existing key-safe `tools/build-mobile-with-youtube.ps1` built the APK; `adb install -r` updated both emulator apps without clearing data. No API key was printed or changed. |
| Physical Android TV / three phone devices / iOS | **NOT TESTED.** No physical devices were connected for this run. |

No QR screenshot is included: a screenshot of a live invitation would disclose its temporary bearer token. No participant credential, API key, or code was saved in this report.

## Build and manual checks

1. Check actual serials with `adb devices`. In `tv_app`, run `.\gradlew.bat :app:testDebugUnitTest :app:assembleDebug --console=plain`. Install `tv_app/app/build/outputs/apk/debug/app-debug.apk` with `adb -s <TV> install -r`.
2. In `mobile_app`, run `flutter analyze --no-pub` and `flutter test`. Use the existing Git-ignored `mobile_app/.env.youtube.json` with `tools/build-mobile-with-youtube.ps1` for the debug APK; install `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` with `adb -s <PHONE> install -r`. Do not paste or print the key.
3. Keep the existing V1 phone pairing. On the TV, open **Join shared session** and keep the QR and 20-character code visible. On the phone, scan the QR or choose **Enter TV code**. If NSD finds no TV, enter the TV's local `ws://<LAN-IP>:8765` address plus the code. For isolated emulators, forward host TCP 18765 to the TV 8765 and use `ws://10.0.2.2:18765`.
4. Confirm `joined` and the TV participant count, then leave or revoke the member. Test saved-credential reconnect, live QR scan, invalid/expired code, and three real phones separately before accepting physical compatibility. The current phone's V2 view is presence only; V1 still controls the queue.

## Changed files

Created: `tv_app/app/src/main/java/com/koke/tv/V2JoinAuthority.kt`, `SecureV2MemberStore.kt`, `TvNsdAdvertiser.kt`; `mobile_app/lib/feasibility/shared_session.dart`, `mobile_app/android/app/src/main/kotlin/com/koke/mobile/SecureV2Storage.kt`, `TvNsdDiscovery.kt`; `tv_app/app/src/test/java/com/koke/tv/V2JoinAuthorityTest.kt`, `mobile_app/test/shared_session_test.dart`; this report and `docs/adr/ADR-016-high-entropy-shared-session-invitations.md`.

Modified: `tv_app/app/src/main/java/com/koke/tv/V2Protocol.kt`, `V2SessionHub.kt`, `PairingServer.kt`, `MainActivity.kt`; `mobile_app/android/app/src/main/kotlin/com/koke/mobile/MainActivity.kt`, `mobile_app/lib/main.dart`; `tv_app/app/src/test/java/com/koke/tv/V2SessionHubSocketTest.kt`; `docs/05-API-AND-COMMUNICATION.md`, `docs/45-MULTI-DEVICE-ARCHITECTURE-AND-PROTOCOL-PLAN.md`, `docs/adr/ADR-015-tv-coordinated-multi-device-session.md`, `docs/adr/README.md`, `README.md`, `PROJECT_STATUS.md`, `CHANGELOG.md`.

## Limits and next milestone

This is a read-only joining prototype. The TV member store caps retained records at 32, so long-lived session turnover needs a lifecycle policy. Android emulator multicast discovery failed; physical LAN discovery is unverified. The phone's V2 credential currently stores one TV relationship. The local V2 WebSocket is plaintext; independent security review and transport protection remain open. The Phase 7.1 intermittent emulator-audio issue and loading-timeout acceptance gap are unaffected. **Next: Phase 8D — TV-authoritative shared queue implementation**, after review of the security and live-join gaps; do not add shared queue controls in 8C.
