# Phase 8J.15 — V2 owner activation synchronization

**Status (2026-11-23): Source fix, tests and both debug builds passed. Live two-phone acceptance pending installation.** The user explicitly prohibited automatic APK installation, so the new binaries have not been exercised on the emulators.

## Confirmed root cause

The TV-local owner action authenticated the PIN and persisted the existing one-way V2 authority marker. The TV UI read that marker and displayed `active`. `V2SessionHub.sessionMode()` also calculated `tv_authoritative` correctly, but included it only in join/resume replies and requested `SESSION_SNAPSHOT` messages. Activation did not publish any event to phones already connected. Both phones therefore retained `foundation_read_only` from their earlier snapshots. The Flutter `canWrite` gate correctly required `joined`, a complete authoritative snapshot and `mode == tv_authoritative`, so Add and shared remote controls stayed disabled. The `SESSION_UPDATE` V2 message type existed but was neither emitted for activation nor applied by the phone. No evidence implicated the PIN, queue/playback revisions, or UI button predicate.

## Fix

After the existing owner PIN and strict cutover checks persist the active marker, `PairingServer` invokes `V2SessionHub.publishAuthorityState` for the current session. The hub sends one sequenced `SESSION_UPDATE` with the TV-calculated mode to every currently authenticated member; delivery is attempted for each socket separately. It never accepts authority from a participant payload. A failed delivery leaves the persisted activation intact and the affected phone can recover its mode from a fresh authoritative snapshot on reconnect.

The phone accepts the update only on its pinned V2 socket, for its saved session, after joining and applying a complete snapshot. It validates the mode and monotonically increasing TV event sequence before changing the cached mode and notifying the UI. Add and playback buttons use the existing `canWrite` gate. Late joins and reconnects still obtain the mode from TV join/resume and authoritative snapshots. Owner session end continues to broadcast `SESSION_ENDED`, which clears the phones' session view and credentials. No queue or playback revision is changed by owner activation.

The owner PIN, WSS authentication and certificate pinning, participant revocation, TV video eligibility, one-way authority marker, and queue/playback revision checks were not changed. Approval and revocation remain TV-local and separate from playback authority.

## Files changed

- `tv_app/app/src/main/java/com/koke/tv/PairingServer.kt` — publish the TV-computed authority after successful owner activation.
- `tv_app/app/src/main/java/com/koke/tv/V2SessionHub.kt` — sequenced session-mode update to every connected participant.
- `mobile_app/lib/feasibility/shared_session.dart` — validate and apply ordered authority updates; notify the phone interface.
- `tv_app/app/src/test/java/com/koke/tv/V2SessionHubSocketTest.kt` — two-phone activation, queue updates, late join, revoked member, TV storage recreation, and session-end coverage.
- `mobile_app/test/shared_session_test.dart` — two-phone projection, reconnect, session-end reset, and delayed/malformed update coverage.
- `docs/05-API-AND-COMMUNICATION.md`, `PROJECT_STATUS.md`, `CHANGELOG.md`, and this report — record the V2 authority event and validation status.

## Validation performed

| Check | Result |
| --- | --- |
| TV JVM suite, including loopback two-phone socket integration and persisted authority recreation | PASS; 64 tests, zero failures |
| Focused Flutter V2 and widget tests | PASS; 21 tests |
| Flutter analysis | PASS; no issues |
| Key-safe TV debug build | PASS; `tv_app/app/build/outputs/apk/debug/app-debug.apk` |
| Key-safe mobile debug build | PASS; `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` |
| Updated APKs on two phone emulators and TV | NOT TESTED; no automatic installation authorized |

The socket test uses loopback transport for hub behavior; it does not replace a live pinned-WSS emulator check. Existing V2 tests cover stale command rejection, credential revocation and queue/playback revision protection. No API key, owner PIN or session credential was printed or changed. No APK was installed, and no application data was cleared.

This workspace's top-level project paths are still untracked in Git, so `git diff` cannot provide a reliable baseline comparison. The exact edited files are listed above.

## Live acceptance still required

Install the two debug APKs over the existing apps without clearing data, then keep both phones connected before using the TV owner action. Confirm both phone notices disappear immediately, both Add buttons and remote controls become enabled, each phone adds a different karaoke result, and both show the same TV queue and playback revisions. Reconnect each phone and restart the TV to check snapshot recovery. End the shared session and confirm both phones lose write controls. Phase 8J.15 is not accepted until those live checks pass; Phase 9 remains deferred.
