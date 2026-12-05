# Phase 8J.6 — explicit PLAY recovery from YouTube error

Date: 2026-11-23. Status: implemented and locally tested; emulator playback unverified.

## Change

`TvSharedPlayback.command` now permits an explicit PLAY when the TV-owned current song is in `error`. It retains the same current queue entry, approved video ID, and playback ID. The existing eligibility reconciliation, authenticated V2 route, expected playback revision, target playback ID, per-participant sequence, and duplicate-command checks still precede this branch. The state machine commits `loading` and the next playback revision to the existing atomic queue/playback file **before** dispatching the existing `load` driver action. It does not create a queue entry, change the queue revision, skip a song, or auto-retry.

The existing Activity `load` path forces the same official YouTube IFrame player to load the selected video and restarts its 45-second loading timer. The existing measured IFrame callbacks alone can mark the TV state `playing`; an accepted command only means the reload was requested. A driver failure or another timeout uses the existing error observation path and publishes the authoritative error snapshot. PLAY from paused/ended still uses `play`; PLAY from interrupted still uses `load`. PLAY while already loading remains rejected.

## Safeguards and tests

The new focused tests verify that an error-state PLAY persists `loading` before the driver sees the command, reloads the identical video/playback ID, advances playback revision once, and leaves queue revision/order unchanged. They also cover a subsequent measured PLAYING event, a second error observation, a failed driver callback returning the song to `error`, duplicate and stale requests, a loading-state duplicate, failed persistence with no reload dispatch, and revocation blocking the old video. Existing tests cover paused and interrupted behavior, two-phone command ordering, natural completion, and duplicate protection.

| Check | Result |
| --- | --- |
| Focused `TvSharedPlaybackTest` | PASS — 13 tests |
| Complete TV `testDebugUnitTest` suite | PASS — 55 tests, 0 failures/errors |
| Flutter analysis | PASS — no issues |
| Relevant mobile `shared_session_test.dart` | PASS — 15 tests |
| Key-safe TV debug build with V2 test-write flag | PASS |
| Key-safe mobile debug build | PASS; phone source unchanged |
| TV emulator IFrame preparation, picture and sound after recovery | NOT TESTED — APKs were not installed |

## APKs and next verification

- TV: `tv_app/app/build/outputs/apk/debug/app-debug.apk`
- Phone: `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`

No APK was installed or app data cleared. On the existing paired emulators, install the TV APK with `adb -s emulator-5556 install -r tv_app\app\build\outputs\apk\debug\app-debug.apk`; install the phone APKs on the **currently verified** phone serials only if needed. Reconnect both phones, reproduce a YouTube error on a TV-approved current video, then press PLAY once. Confirm a new authoritative `loading` snapshot with the same current song and playback ID, a single revision increase, actual IFrame preparation, video frames, and independently audible sound. Confirm a second failure returns to `error` without advancing the queue. Do not infer sound from `PLAYING` alone.

## Changed files

- `tv_app/app/src/main/java/com/koke/tv/TvSharedPlayback.kt` — explicit error-state reload through existing durable PLAY transition.
- `tv_app/app/src/test/java/com/koke/tv/TvSharedPlaybackTest.kt` — focused recovery and safeguard tests.
- `README.md`, `PROJECT_STATUS.md`, `CHANGELOG.md`, and this report — status and verification limits.

The original cause of the YouTube timeout remains unverified. This change supplies an explicit recovery route; it does not establish that a particular video or emulator WebView will successfully prepare.
