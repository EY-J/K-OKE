# Phase 8I.3 — real YouTube player integration

**Status (2026-11-22): TV V2 player bridge implemented; final source tests and debug build PASS.** The V1 phone-owned path remains the production authority. V2 queue/playback network writes and the V1-to-V2 cutover remain disabled. Live V2 playback is NOT VERIFIED.

## Player driver and recovery

`PairingServer` now supplies a real `TvYouTubePlaybackDriver` to the existing V2 playback state machine, including newly opened shared-session foundations. The driver posts actions to the TV Activity thread. `MainActivity` routes V2 load, Play, Pause, Seek, Replay and Stop to its existing `YouTubeWebPlayer` and existing playback methods; it does not create a second WebView or alter the audio path. Before execution, the Activity checks the TV authority latch and current playback ID/video to discard queued actions for an older song. Dispatch failures set an error instead of silently claiming playback.

For a persisted current song, TV startup can **cue** the video through the official IFrame player without autoplay. The added `kokeCueVideo` function uses the official `cueVideoById` API. Recovery keeps the TV-owned playback record interrupted; an explicit Play command uses the existing load path and its saved position. Cued/API-ready states are not treated as actual playback. If a cued video unexpectedly starts while the state is interrupted, the Activity asks the existing player to pause it.

## Measured IFrame events

The existing JavaScript bridge still reports API readiness, video state, time, autoplay blocking and errors. A V2 event mapper accepts only callbacks for the currently selected video. Real PLAYING, PAUSED and BUFFERING callbacks update the TV-owned snapshot; requested Play alone remains `loading` or `requested_play`. An active video's ENDED callback reaches the Phase 8I.2 one-time durable queue advancement. Old playback IDs and stale video callbacks cannot advance a newer song. IFrame errors and the existing 45-second load timeout mark the current V2 playback as error **without removing upcoming songs**. The resulting V2 snapshot is broadcast by the existing hub; V1 callbacks retain their previous route while V1 is authoritative.

## Focused validation

| Check | Result |
| --- | --- |
| Load, Play, Pause, Seek, Replay, Stop and Cue reach the player-thread driver in order | PASS — JVM driver test with an injected player target |
| Matching PLAYING/PAUSED/BUFFERING/ENDED and error callbacks map to measured V2 state; API READY/CUE do not claim playback | PASS — 2 JVM event-mapper tests |
| Actual PLAYING/PAUSED observations update TV state; error retains current/upcoming | PASS — focused playback state-machine test |
| Duplicate completion and stale playback events do not consume another song | PASS — focused playback state-machine tests |
| Recreated interrupted playback does not dispatch autoplay | PASS — focused playback state-machine test |
| V2 hub snapshot/broadcast and command guards | PASS — 8 focused hub socket tests |
| TV debug APK before the final Replay error-recovery edit | PASS — `tools/build-tv-with-youtube.ps1` using the existing ignored TV key |
| Focused tests after the final Replay edit | PASS — 19 JVM tests, zero failures or errors |
| Key-safe TV debug build after the final Replay edit | PASS — `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-tv-with-youtube.ps1` |
| Live V2 IFrame picture, sound and automatic transition on emulator/physical TV | NOT TESTED — production V2 writes remain closed; no cutover or APK install |

Final verification inspected the narrow V2 Replay fix: after a successful Replay command, the Activity clears its stale error, sets loading, and restarts the existing load timeout. The focused rerun against this **final source** comprised **19 JVM tests, zero failures or errors**: `TvSharedPlaybackTest` (8), `TvYouTubePlaybackDriverTest` (1), `TvV2YouTubeEventMapperTest` (2), and `V2SessionHubSocketTest` (8). The key-safe TV debug build then exited successfully and produced `tv_app/app/build/outputs/apk/debug/app-debug.apk`. No source was modified during final verification. No full TV or Flutter suite ran, and no APK was installed. Neither V2 video frames nor audible sound were witnessed, so neither is claimed as passed.

## Exact files changed

- `tv_app/app/src/main/java/com/koke/tv/MainActivity.kt` — V2 driver target, authority checks, restore cue and measured event routing.
- `tv_app/app/src/main/java/com/koke/tv/PairingServer.kt` — inject the real driver, expose gated V2 observation and local restore cue.
- `tv_app/app/src/main/java/com/koke/tv/V2SessionHub.kt` — expose the current playback snapshot to the local TV bridge.
- `tv_app/app/src/main/java/com/koke/tv/YouTubeWebPlayer.kt` and `tv_app/app/src/main/assets/youtube_player.html` — add a cue-only official IFrame operation.
- New `tv_app/app/src/main/java/com/koke/tv/TvYouTubePlaybackDriver.kt` and `TvV2YouTubeEventMapper.kt`.
- `tv_app/app/src/test/java/com/koke/tv/TvSharedPlaybackTest.kt`; new `TvYouTubePlaybackDriverTest.kt` and `TvV2YouTubeEventMapperTest.kt`.
- This report, `PROJECT_STATUS.md`, and `CHANGELOG.md`.

## Remaining blockers

The phone V2 client still has no production mutation route; V2 queue/playback write flags and the one-way authority cutover remain closed. Actual Android WebView V2 execution, restored cue behavior on a device, V1 post-build regression and audible playback require a later focused emulator/physical-device check after a safe V2 test or cutover path exists. The owner-only approval, TV eligibility gate, WSS pinning, V1 pairing and application data were not changed.
