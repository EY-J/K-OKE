# Phase 8H.2 — shared session PIN joining

**Status (2026-11-21): implemented and verified with one live QR + PIN emulator join and credential-based recovery after phone and TV app restarts.** V2 remains a read-only foundation. V1 search, queue and playback remain authoritative. No application data was cleared.

## Owner and participant flow

The already-enrolled owner opens **TV owner review**, enters the private 8–12 digit owner PIN on the TV D-pad, then selects **Open shared session**. That local call authenticates through the existing owner verifier and creates a fresh session ID and random six-digit participant PIN. The TV displays one shared PIN and a rotating ten-minute secure QR (600,000 ms; extended from two minutes on 2026-11-23). The owner PIN never goes to a phone or WebSocket.

A phone scans the TV QR, or uses **Paste session QR (emulator)** in a debug build, then enters the shared six-digit PIN in an obscured field. The QR supplies the exact TV certificate SHA-256 pin and WSS endpoint. The phone verifies the certificate and TV invitation proof before sending the participant PIN inside pinned WSS. The TV validates the PIN and issues a unique participant ID and 256-bit secret, sealed for that phone. The phone stores this individual session credential in its existing Android platform-secure storage. QR alone cannot join; the shared PIN is not a remote-control or reviewer credential.

On reconnection the phone rechecks the saved certificate pin and proves possession of its individual credential, without asking for the shared PIN again. TV encrypted atomic storage retains the active session ID, PIN verifier and redisplay material, attempt/lockout state, and member credentials across TV app restart. Five PIN attempts trigger a five-minute persistent lockout; the QR also retains per-source and per-invitation rate limits. Ending the session requires the owner PIN, marks it closed, drops all member credentials, notifies connected phones with `SESSION_ENDED`, closes their sockets, and stops V2 advertisement. A later owner-opened session gets a new ID; old credentials cannot resume. Individual participant revocation remains available. No fixed 30-day participant expiry applies while a session stays open.

Manual first-time PIN-only joining remains paused: unauthenticated NSD discovery or a typed PIN cannot establish the TV's pinned certificate. A fresh QR is required for first join. The TV-owned eligibility registry and owner-only approval/revocation are unchanged. Ordinary V2 participants have equal read-only membership; production shared queue and playback writes remain disabled pending the separate cutover and live eligibility checks.

## Verification

| Check | Result |
| --- | --- |
| Owner PIN enrollment/local authorization | Existing owner tests: 5 passed; owner enrolled previously on TV emulator |
| Owner-opened session, same PIN for multiple members, unique credentials | Focused JVM authority and socket tests passed |
| Bad PIN limits, persisted lockout, authority recreation, session end, old credential rejection | Focused JVM authority/socket tests passed |
| QR parser requires PIN; expired/invalid QR and pin mismatch rejected | Focused Flutter shared-session tests: 6 passed |
| TV debug build | Passed after final TV edit |
| Mobile debug build | Passed through Git-ignored YouTube-key build helper; key not printed |
| Emulator install | TV installed once and phone twice with `adb install -r` on TV `emulator-5556` and phone `emulator-5554`; second phone install was required for the PIN-dialog fix; no data clear |
| Owner opens session locally | PASS: owner reported **Shared session updated**; TV showed a shared PIN/QR and its protected session file changed |
| Live QR + PIN join | PASS: fresh TV QR decoded from ADB screenshot and entered character-for-character into phone emulator; TV displayed participant PIN was entered over pinned WSS; phone showed **Status: joined · Connected phones: 1**, TV showed **Connected phones: 1** |
| Reconnection after phone process restart | PASS: phone auto-resumed without QR/PIN; TV retained one participant |
| Reconnection after TV process restart | PASS: TV retained active shared session and phone reconnected; TV showed one participant |
| Live owner end/revocation and two simultaneous real phones | NOT TESTED; focused JVM tests cover close/new-session invalidation and distinct credentials |
| Physical Android TV and multi-phone live join | NOT TESTED |

The first live join attempt exposed a phone-only Flutter dialog lifecycle bug: the PIN dialog's `TextEditingController` was disposed while its widget still depended on it, producing a red framework assertion screen. Replacing that controller with local `onChanged` text state fixed the crash. The final installed phone APK completed the live join and both restart recovery checks. ADB text input initially lost JSON quotes/backslashes/spaces; the final workflow compared every entered character with the freshly decoded QR before joining. Neither the PIN nor QR token is recorded in this report.

The focused JVM tests use an in-memory member repository to exercise lifecycle logic; they do not prove Android Keystore behavior on the physical TV. The live restart checks exercised the actual emulator Keystore-backed files and pinned WSS route. The focused Flutter certificate test checks a matching pin and rejects a mismatch. The TV debug build has no TV YouTube API key; its independent availability checks continue to fail closed. The existing mobile Git-ignored key was supplied without displaying it. No live karaoke playback or shared queue mutation was tested in this milestone.

## Exact changed files

- TV: `V2JoinAuthority.kt`, `SecureV2MemberStore.kt`, `V2SessionHub.kt`, `PairingServer.kt`, `MainActivity.kt` under `tv_app/app/src/main/java/com/koke/tv/`.
- Phone: `mobile_app/lib/feasibility/shared_session.dart`, `mobile_app/lib/main.dart`.
- Focused tests: `tv_app/app/src/test/java/com/koke/tv/V2JoinAuthorityTest.kt`, `V2SessionHubSocketTest.kt`, and `mobile_app/test/shared_session_test.dart`.
- Decisions/contracts: `docs/adr/ADR-022-owner-opened-shared-pin-session.md`, `docs/adr/ADR-016-high-entropy-shared-session-invitations.md`, `docs/adr/README.md`, `docs/04-DATABASE-DESIGN.md`, `docs/05-API-AND-COMMUNICATION.md`.
- This report, `README.md`, `PROJECT_STATUS.md`, and `CHANGELOG.md`.

## Remaining gate and Phase 8I readiness

The protocol, local storage and one live emulator QR + PIN join now work. A live multi-phone session, live owner-end revocation, physical TV Keystore and WSS behavior, TV-specific YouTube API key, and trusted eligibility verification remain open. Phase 8I must not turn on V2 shared writes until those gates and the explicit V1-to-V2 authority cutover are resolved. The existing V1 experience remains the production path.
