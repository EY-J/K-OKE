# Phase 8J.4 — V2 playback revision diagnostics

Date: 2026-11-23. Status: instrumentation built; live cause not yet captured.

## Scope and implementation

No playback decision, revision check, queue mutation, pairing flow, or authority gate was changed. Debug builds emit structured `KOKE_V2_DIAG` events with UTC/epoch timestamp, device, event, request ID where applicable, and separate playback and queue revisions. Release Flutter removes the `kDebugMode` branch; release TV builds skip the `BuildConfig.DEBUG` logger. Log fields are fixed at call sites and exclude QR data, API keys, PINs, tokens, credentials, song titles, and full session IDs.

Phone events: `socket_connected`, `authenticated`, `command_sent`, `command_ack`, `snapshot_requested`, `snapshot_applied`, `snapshot_ignored`, `playback_event_applied`, `playback_event_ignored`, `command_snapshot_complete`. A random, short diagnostic client label and incrementing connection generation distinguish the two phones and successive WSS sockets. Flutter `debugPrint` places the searchable marker in Android logcat.

TV events: `command_received`, `revision_validation`, `command_result`, `playback_changed`, `playback_observed`, `snapshot_published`. The TV uses Android `Log.d` with tag `KOKE_V2_DIAG`. Playback observation logging is limited to state changes, rather than every position update. The TV's socket connection label and request ID correlate an incoming command with its response and snapshot. The diagnostic revision read is side-effect-free; it does not call the restoring/reconciling snapshot method.

Illustrative format only; these lines are **not** captured emulator evidence:

```text
KOKE_V2_DIAG ts=2026-11-23T00:00:00Z device=phone client=demo generation=2 event=command_sent request=example type=PAUSE expected_playback_rev=4 local_playback_rev=4 queue_rev=9
KOKE_V2_DIAG ts=1795363200000 device=tv event=revision_validation request=example type=PAUSE accepted=false reason=stale_playback_revision expected_playback_rev=4 tv_playback_rev=5
KOKE_V2_DIAG ts=2026-11-23T00:00:01Z device=phone client=demo generation=2 event=snapshot_applied request=refresh tv_playback_rev=5 tv_queue_rev=9 before_playback_rev=4 local_playback_rev=5 authoritative=true
```

## Checks performed

| Check | Result |
| --- | --- |
| Flutter analysis | PASS — no issues |
| Focused `shared_session_test.dart` | PASS — 15 tests, including delayed/duplicate snapshots, lower revision after restart, two-phone revision convergence, command serialization and stale event rejection |
| Focused TV `TvSharedPlaybackTest` and `V2SessionHubSocketTest` | PASS — 18 JVM tests, no failures; includes sequential two-phone Play/Pause/Seek/Next and stale Next rejection |
| Key-safe mobile debug build | PASS — `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` |
| Key-safe flagged TV debug build | PASS — `tv_app/app/build/outputs/apk/debug/app-debug.apk` |
| Live three-emulator diagnostic capture | NOT TESTED — APKs were not installed, as requested |

The tests verify existing state rules and that debug instrumentation compiles. They do not establish the cause of the live `stale_playback_revision` symptom.

## Install and capture, PowerShell

From the K-OKE repository root, first confirm assignments using `adb devices -l`. The commands below use the assignments supplied for this phase and preserve app data:

```powershell
adb -s emulator-5554 install -r .\mobile_app\build\app\outputs\flutter-apk\app-debug.apk
adb -s emulator-5558 install -r .\mobile_app\build\app\outputs\flutter-apk\app-debug.apk
adb -s emulator-5556 install -r .\tv_app\app\build\outputs\apk\debug\app-debug.apk
```

With both phones joined over pinned WSS, send Play from Phone 1, Pause from Phone 2, Seek from Phone 1, and Next from Phone 2. Wait for each TV snapshot before the next command. If a stale-revision rejection appears, immediately collect a bounded dump from each device. These commands filter to the diagnostic marker and do not use `--pid`:

```powershell
adb -s emulator-5554 logcat -d -v threadtime -s 'flutter:I' 'KOKE_V2_DIAG:D' '*:S' | Select-String -SimpleMatch 'KOKE_V2_DIAG' | ForEach-Object { $_.Line } | Set-Content .\phone1-v2-diag.log
adb -s emulator-5556 logcat -d -v threadtime -s 'KOKE_V2_DIAG:D' '*:S' | Select-String -SimpleMatch 'KOKE_V2_DIAG' | ForEach-Object { $_.Line } | Set-Content .\tv-v2-diag.log
adb -s emulator-5558 logcat -d -v threadtime -s 'flutter:I' 'KOKE_V2_DIAG:D' '*:S' | Select-String -SimpleMatch 'KOKE_V2_DIAG' | ForEach-Object { $_.Line } | Set-Content .\phone2-v2-diag.log
```

If the phone's Flutter logger uses a different Android tag on that emulator, use `adb -s SERIAL logcat -d -v threadtime | Select-String -SimpleMatch 'KOKE_V2_DIAG'` for that device. Keep captures local and inspect them before sharing; no request payloads or credentials should appear in these diagnostic events.

Correlate one `request` value across `command_sent`, TV `command_received`/`revision_validation`/`command_result`, phone `command_ack`, `snapshot_published`, and `snapshot_applied` or `snapshot_ignored`. Compare `expected_playback_rev` to the TV's `tv_playback_rev`, then compare both phones' latest accepted snapshot and `generation`. Repeat after a temporary disconnect and after TV app restart. A truly stale command must still be rejected; the logs will show where the two revisions diverged.

## Changed files

- `mobile_app/lib/feasibility/shared_session.dart`
- `mobile_app/test/shared_session_test.dart`
- `tv_app/app/src/main/java/com/koke/tv/V2SessionHub.kt`
- `tv_app/app/src/main/java/com/koke/tv/TvSharedPlayback.kt`
- `tv_app/app/src/test/java/com/koke/tv/TvSharedPlaybackTest.kt`
- This report, `PROJECT_STATUS.md`, and `CHANGELOG.md`

## Remaining limit

The exact live mismatch is unknown until both new phone APKs and the TV APK are installed and one rejection is captured. This phase intentionally did not alter playback behavior or claim that the rejection is fixed.
