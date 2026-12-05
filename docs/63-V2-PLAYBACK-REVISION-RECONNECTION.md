# Phase 8J.3 — V2 playback revision after reconnection

Date: 2026-11-22

## Finding

The TV correctly rejects a playback command whose expected playback revision differs from its current revision. Queue revision is separate and does not establish the playback revision. The phone's complete-snapshot projection already replaced a higher cached playback revision with a lower TV revision after a restart. The remaining phone receive path nevertheless accepted any `SESSION_SNAPSHOT` for the same session, including a delayed reply to an older request, and did not order snapshots and broadcasts by the TV's event `sequence`. Such a reply could replace newer playback state, causing the next command to carry an outdated revision. This is a confirmed code defect; the precise ordering of the previously observed emulator rejection was not captured, so its direct attribution remains unverified.

## Correction

- A phone now applies only snapshots correlated to its pending request ID.
- TV snapshots, queue updates, and playback updates must advance the TV event sequence on the current authenticated socket. A delayed older snapshot cannot overwrite a newer broadcast.
- The initial post-authentication snapshot uses the same correlated request path. Shared writes remain disabled until a complete snapshot is accepted.
- A superseded snapshot triggers one bounded refresh attempt. The TV's stale-revision and playback-ID checks remain unchanged.
- Reauthentication resets the sequence gate and projection, allowing a lower TV playback revision to replace the old cache after TV restart. No V1 routing, WSS pinning, authority gate, or queue data was changed.

## Validation

| Check | Result |
| --- | --- |
| Focused Flutter V2 shared-session tests (15) | PASS |
| Flutter analysis | PASS — no issues |
| Focused TV playback and V2 socket JVM tests | PASS |
| Key-safe mobile debug APK build | PASS — `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` |
| Live two-phone reconnection / sequential Play, Pause, Seek, Next | NOT TESTED on the new APK; no installation authorized for this phase |

The focused phone tests cover a delayed snapshot after a newer playback event, two phones accepting a lower TV revision after reconnect, sequential command serialization using the TV revision, and stale-event rejection. The TV tests preserve command and revision validation. These are local tests, not a live emulator pass.

## Changed files

- `mobile_app/lib/feasibility/shared_session.dart`
- `mobile_app/test/shared_session_test.dart`
- This report, `PROJECT_STATUS.md`, and `CHANGELOG.md`

## Manual emulator verification

After installing the new phone APK on both phones without clearing data, reconnect both phones to the TV through pinned WSS. Confirm both receive one complete TV snapshot and the same playback revision. Send Play from phone 1, Pause from phone 2, Seek from phone 1, and Next from phone 2, waiting for each new authoritative snapshot before the next command. Temporarily disconnect and reconnect both phones; repeat. Restart the TV app and confirm both phones adopt its restored playback revision even if lower than their old cache. A command deliberately sent with an old revision must still be rejected. Preserve the shared queue throughout.
