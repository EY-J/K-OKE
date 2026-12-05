# Phase 8J.13.1 — playback revision synchronization hotfix

Date: 2026-11-23. Status: hotfix built and live three-song acceptance passed on emulators.

## Confirmed failure

The actual failing requests were `PLAY` commands from both connected phones after the previous song ended and new songs were added. Phone 2's request `d5qij2uS_rEg51QqpR57xg` and Phone 1's request `NTI5WxGNPdTgw4sKYvioKw` each sent expected playback revision **2** with queue revision **21**. The TV's in-memory playback revision was also **2**, so its first revision check passed. Its durable queue file held playback revision **0**, and `TvSharedQueue.commitPlayback` rejected the proposed revision **3** with `stale_playback_revision`. Each phone then requested and applied a TV snapshot, which still advertised playback revision 2; retrying could not resolve the mismatch. The TV was idle because the earlier song had ended with no upcoming entries. The later three entries were present in upcoming and could not be promoted by `PLAY`.

The defect is in `TvSharedQueue.mutate`: queue-only Add, Remove, Reorder and Clear reconstructed `State` with constructor defaults for `playback`, `playbackHighWater` and `playbackCommands`. That reset the durable playback revision, current-song record and playback command history on every queue edit, while the `TvSharedPlayback` instance retained its in-memory revision. This was a storage consistency failure, not an outdated phone snapshot or a double `ENDED` increment.

## Fix

Queue mutations now copy the existing state and replace only queue revision, entries and queue command history. The durable playback record, playback revision and playback command deduplication history remain intact. Existing stale-revision validation, TV authority, open karaoke policy, WSS authentication, and the single atomic queue-to-current commit remain unchanged. The phone still refreshes the authoritative TV snapshot after every command acknowledgment, including rejection; it does not automatically retry Next or Play.

`KOKE_V2_DIAG` now includes the TV's in-memory and stored playback revisions, playback ID, current song ID, status, queue revision, event sequence, connection generation and last transition reason at command receipt/result. The phone records its local playback ID/status and last accepted TV event sequence with command send/ack. No credentials, PINs or API keys are logged.

The IFrame JavaScript callback reports a video ID, while the TV assigns a playback ID when accepting the callback. Duplicate and previous-song `ENDED` events are rejected by the TV state machine; the HTML callback itself does not carry a YouTube-provided playback ID. A same-video delayed event after Replay remains a separate bridge limitation requiring live observation. No IFrame or audio code was changed for this storage hotfix.

## Verification

| Check | Result |
| --- | --- |
| Focused TV queue, playback and two-phone socket tests | PASS — 27 tests, 0 failures |
| Queue Add after Play, storage recreation, natural completion and Add after completion | PASS — new focused regression case |
| Manual Next versus natural `ENDED` in either order | PASS — new focused regression case |
| Focused Flutter shared-session tests | PASS — 16 tests |
| Flutter analysis | PASS — no issues |
| Key-safe TV debug build with explicit V2 development gate | PASS |
| Key-safe mobile debug build | PASS |
| Install without uninstalling or clearing data | PASS — TV `emulator-5556`, phones `emulator-5554` and `emulator-5558` |
| First live `PLAY` after restoring three upcoming songs | PASS — expected/in-memory/stored revisions all 0, TV committed playback revision 1 and queue revision 26; Zombie video frames visible; user confirmed audible backing; both phones applied revision 1 and queue revision 26 |
| Natural three-song advancement and final idle | PASS — Zombie ended in the IFrame and TV promoted NARDA (playback revision 9 to 10; queue 26 to 27). NARDA ended and TV promoted BUKO (revision 25 to 26; queue 27 to 28). BUKO ended and TV returned to idle (revision 32 to 33; queue stayed 28). Both phones received the authoritative transitions and final idle. Video frames were observed for each song, and the owner independently confirmed audible backing for all three. Seek commands occurred during playback, so this was not an uninterrupted full-duration listening run. |
| Add after final completion, then Play | PASS — BUKO was added through authenticated shared search after the final idle state (queue revision 29). Phone, TV memory and TV storage all used playback revision 33. TV accepted PLAY, durably committed revision 34 and promoted BUKO (queue revision 30); no stale-revision rejection occurred. |

The previous TV queue was in the already corrupted state before installation. Restarting the updated TV app correctly loaded its durable playback revision 0 and retained queue revision 21; it did not invent a missing current song. During the live check an unintended phone tap cleared the three upcoming entries. They were restored through the authenticated phone search UI in the same order: Zombie, NARDA, BUKO. No application data, PIN, certificate or pairing credential was cleared. This acceptance was emulator-only; physical TV compatibility and the same-video delayed IFrame event after Replay remain unverified.

## Changed files

- `tv_app/app/src/main/java/com/koke/tv/TvSharedQueue.kt` — preserve durable playback fields during queue-only mutations.
- `tv_app/app/src/main/java/com/koke/tv/TvSharedPlayback.kt` — retain last transition reason for bounded diagnostics.
- `tv_app/app/src/main/java/com/koke/tv/V2SessionHub.kt` — correlate received/result commands with stored state and event sequence.
- `mobile_app/lib/feasibility/shared_session.dart` — add playback identity and last TV event sequence to debug diagnostics; no command behavior change.
- `tv_app/app/src/test/java/com/koke/tv/TvSharedQueueTest.kt` — storage recreation and queue-add regression.
- `tv_app/app/src/test/java/com/koke/tv/TvSharedPlaybackTest.kt` — Next/ENDED ordering regression.
- `PROJECT_STATUS.md`, `CHANGELOG.md`, and this report.

Build outputs: `tv_app/app/build/outputs/apk/debug/app-debug.apk` and `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`.
