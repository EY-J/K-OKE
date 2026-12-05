# Phase 8J.13 — continuous karaoke queue

Date: 2026-11-23. Status: implemented and locally tested; live two-phone playback acceptance pending.

## Finding and implementation

The TV already had an atomic queue-to-current commit and a player `ENDED` callback, but natural completion and manual Next selected upcoming entries through separate paths. Completion also accepted an `ENDED` callback from some non-playing states, and Replay reused the old playback ID. A delayed completion could therefore be confused with a replayed run. The TV did not advance on permanent YouTube video errors.

`TvSharedPlayback` now uses one selection and durable `commitPlayback` path for manual Next, natural completion and permanent-video failure. It promotes the first eligible upcoming entry, removes it from upcoming, assigns a new playback ID, increments the appropriate revisions and dispatches the existing IFrame load only after persistence succeeds. With no upcoming entry it commits idle/current-null and stops the player. Failed persistence leaves the previous current song and queue in place. Duplicate or old playback IDs cannot advance again. Replay reloads the same video with a fresh playback ID and leaves the queue revision and upcoming entries unchanged. Existing authentication, expected-revision checks and TV authority gates still apply.

Only IFrame error codes `2` (invalid video ID), `100` (unavailable/private), `101` and `150` (embedding denied), tied to the selected video, trigger automatic skip. Unknown errors, HTML5 error `5`, API failures and load timeouts retain the current song in error for explicit recovery. Automatic skips are capped at three consecutive video failures and reset after measured playback. This limit avoids an unbounded failure chain. The TV broadcasts its queue and playback snapshots after each successful transition; phones remain snapshot consumers.

## Verification

| Check | Result |
| --- | --- |
| Focused TV playback, IFrame mapper and two-phone socket test | PASS — 20 tests, 0 failures |
| Three-song natural completion, duplicate/stale completion, empty-queue idle, Replay, permanent-error skip | PASS — TV JVM tests |
| Two-phone authoritative snapshot/reconnection, V1/V2 isolation and phone queue behavior | PASS — 44 focused Flutter tests |
| Flutter analysis | PASS — no issues |
| Key-safe TV debug build with explicit V2 development write flag | PASS |
| Key-safe mobile debug build | PASS |
| Live three-song playback, both phones updating, actual picture and audible backing | NOT TESTED — APKs were not installed |

The focused tests use a fake TV player driver. They prove command dispatch and state persistence, not that YouTube will render a particular video or produce sound. The IFrame callback carries a video ID but no playback ID, so an unusually late callback for a replay of the **same video** cannot be distinguished at the HTML bridge solely by its video ID. The TV state machine rejects old playback IDs and `ENDED` while loading, but this bridge limitation requires live observation. Production V2 writes and V1-to-V2 cutover remain disabled.

## Changed files

- `tv_app/app/src/main/java/com/koke/tv/TvSharedPlayback.kt` — shared promotion, Replay identity, completion guards and bounded permanent-error advancement.
- `tv_app/app/src/main/java/com/koke/tv/V2SessionHub.kt` — authoritative error-skip broadcast.
- `tv_app/app/src/main/java/com/koke/tv/PairingServer.kt` — guarded TV error-skip entry point.
- `tv_app/app/src/main/java/com/koke/tv/MainActivity.kt` — route explicit IFrame permanent errors into the TV state machine.
- `tv_app/app/src/main/java/com/koke/tv/TvV2YouTubeEventMapper.kt` — classify exact video-specific permanent errors.
- `tv_app/app/src/test/java/com/koke/tv/TvSharedPlaybackTest.kt`, `TvV2YouTubeEventMapperTest.kt` and `V2SessionHubSocketTest.kt` — focused regression coverage, including identical two-phone broadcasts after natural completion.
- `PROJECT_STATUS.md`, `CHANGELOG.md` and this report — results and remaining limits.

APKs: `tv_app/app/build/outputs/apk/debug/app-debug.apk` and `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`. Both build helpers read local Git-ignored key configuration without displaying its value. No phone source or IFrame HTML was changed. No APK was installed and no app data was cleared.

## Live acceptance steps

With authorization to install without clearing data, install the two APKs on the correct TV and phone emulators. Pair two phones over pinned WSS, queue three distinct karaoke results, start the first and let all three end naturally. Confirm each video frame and backing audio with a human listener, both phones' current/upcoming song and revisions after every transition, and final TV idle. Then separately test Next, Replay, a known non-embeddable video, duplicate/stale events and reconnect. Do not treat `PLAYING` alone as audio proof.
