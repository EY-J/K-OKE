# Phase 4 — queue and session management

**Status (2026-11-19): implemented and locally tested; full three-song acceptance remains blocked.** This is document 38 because document 37 already records the YouTube audio investigation. No previous report was overwritten.

## Existing foundation and design

The audit found an existing phone-owned in-memory upcoming queue with duplicate prevention, add, remove, Play Now, and manual queued Play. The authenticated protocol already had command acknowledgments, idempotent TV commands, resume, heartbeat, and IFrame playback status. It lacked a separate current entry, clear/skip, actual-ended advancement, tagged playback IDs, revisioned snapshots, and a TV queue mirror. The implementation extends those parts. It retains the official IFrame player, Media3 test tone, QR pairing, authenticated WebSocket, SQLite approval history, and debug-only arbitrary-ID diagnostic.

The phone owns `current`, up to 30 unique `upcoming` entries, the revision, and eligibility checks. `youtube.load` carries a unique `playback_id` for public sessions. The TV reports `source`, `playback_id`, `video_id`, actual IFrame state, position, duration, and errors in `playback.status`. The phone accepts a terminal `ended` or `error` only when session, playback ID, and video ID match its current entry, then processes that playback ID once. It selects the next eligible entry and sends a new acknowledged load. The TV does not choose queue order.

`session.snapshot` is an authenticated, acknowledged, revisioned mirror of current and upcoming titles. The TV rejects malformed or older snapshots. On reconnect, the phone rechecks eligibility and resends its snapshot. If the TV already has the same playback ID and video, it continues without a reload. If the player state was lost, the current video restarts from the beginning. The queue remains in phone process memory, so a phone process death loses the session. The snapshot does not grant arbitrary IDs access to the public queue.

Phone states are `idle`, `loading`, `playing`, `paused`, `ended`, `error`, and `reconnecting`. A command acknowledgment sets `loading`; only a matching TV status sets `playing`. `buffering`/`cued` map to loading; autoplay blocking shows the instruction to use the visible official controls. A terminal IFrame error advances to the next eligible entry, or leaves a visible error when none remains. Skip stops the TV and advances, or leaves both sides idle. Clear affects upcoming only.

## Emulator evidence

- Both updated debug APKs were installed with `adb install -r` on TV `emulator-5554` and phone `emulator-5556`; app data was preserved. The existing camera-free QR helper paired the devices and reported PASS. ADB forwards remained TV `tcp:18765 -> tcp:8765` and phone `tcp:19000 -> tcp:9000`.
- The keyless public phone search found human-approved `0001 Totoy Bibo` from SQLite while displaying a clear live-API configuration error. See approved search screenshot (historical screenshot excluded from public repository).
- After the final small error-tagging and deduplication changes, both exact final APKs were rebuilt, installed and paired again. Play Now still rendered the approved video's actual opening frames; see final TV screenshot (historical screenshot excluded from public repository).
- Adding `0001` changed the TV mirror to `UP NEXT • 1` with `Totoy Bibo`. Playing the queued entry changed the TV to `YOUTUBE • PLAYING`, `NOW PLAYING · YOUTUBE`, `Totoy Bibo`, and changed the phone's current section to `TV: playing`; the upcoming queue became empty. See phone current and queue screenshot (historical screenshot excluded from public repository) and actual timed lyric frame on the TV (historical screenshot excluded from public repository). The project owner personally confirmed its backing track was audible again on the exact final APKs. This is a one-song audio pass; the IFrame state alone was not used as audio proof.
- A controlled temporary socket drop while `0001` played recovered the authenticated connection without reloading the video: the TV reported 46.5 seconds before (historical screenshot excluded from public repository), then 66.5 seconds after (historical screenshot excluded from public repository), and its recovered-session count increased from 1 to 2. This verifies continuity for that one run, not all network failure modes.
- Tapping phone Skip with no upcoming entry changed the TV to `NO MEDIA • IDLE` and `UP NEXT • 0`. See TV idle screenshot (historical screenshot excluded from public repository).
- During an earlier attempted reconnect check, Android installed a new WebView package and killed the TV app process (`ActivityManager: Killing com.koke.tv ... due to installPackageLI`). That process restart required TV app relaunch and fresh QR pairing; it was not a temporary socket recovery test. A later TV relaunch briefly showed `SERVER ERROR` and did not answer WebSocket handshakes; force-stopping and relaunching the TV app restored the server. The controlled socket-drop run above passed after this emulator disturbance.
- A three-song consecutive real karaoke run was **NOT TESTED**. The installed APK has no YouTube Data API key and only one approved song. Earlier [emulator audio intermittency](37-YOUTUBE-AUDIO-DIAGNOSIS.md) is still an operational risk even though the owner heard `0001` in this run. Automatic next passed automated tests but has not yet been witnessed with three actual videos on the emulators.

## Automated and build checks

`flutter analyze` reported no issues. All **59 Flutter tests passed**, including 20 focused queue/session tests covering capacity, duplicate taps, Play Now, removal, clear, Skip, completion, three synthetic songs in order, duplicate/stale events, errors, reconnect snapshots, revoked current entries, and pre-ack status. The three-fixture test does not replace the required three-real-song check. The final `flutter build apk --debug` and TV `.\gradlew.bat assembleDebug --console=plain --quiet` both succeeded. Both final APKs were installed with `adb install -r`; SQLite data was preserved and approved song `0001` remained searchable.

## Files changed

| File | Change |
| --- | --- |
| `mobile_app/lib/songbook/session_queue.dart` | Unique, capped upcoming entries and removal helpers. |
| `mobile_app/lib/songbook/songbook_controller.dart` | Phone current/queue authority, Play Now, clear, Skip, terminal advancement, eligibility on add/load/reconnect, snapshots and state mapping. |
| `mobile_app/lib/songbook/songbook_section.dart` | Minimal current/Skip/clear controls and truthful result state; existing layout retained. |
| `mobile_app/lib/feasibility/connection.dart` | Tagged playback status and acknowledged load/snapshot commands on the existing socket. |
| `mobile_app/lib/main.dart` | Binds the existing connection and controller callbacks. |
| `mobile_app/test/songbook_queue_test.dart` | Focused queue/session/reconnect tests. |
| `tv_app/app/src/main/java/com/koke/tv/PairingServer.kt` | Validated, idempotent authenticated snapshot and tagged playback status. |
| `tv_app/app/src/main/java/com/koke/tv/MainActivity.kt` | TV snapshot mirror, current ID tracking, IFrame terminal handling, stop, and minimal queue title display. |
| `tv_app/app/src/main/java/com/koke/tv/YouTubeWebPlayer.kt` | Stop bridge clears any pending pre-ready load. |
| `tv_app/app/src/main/assets/youtube_player.html` | IFrame events include the actual video ID; official player unchanged. |
| `shared/PROTOCOL-DRAFT.md`, `docs/05-API-AND-COMMUNICATION.md` | Phase 4 wire contract and recovery policy. |
| `README.md`, `PROJECT_STATUS.md`, `CHANGELOG.md`, this report | Status, instructions, evidence, and limitations. |
| `docs/phase4-search.png`, `docs/phase4-playing-phone-lower.png`, `docs/phase4-tv-playing.png`, `docs/phase4-final-tv.png`, `docs/phase4-before-link-drop.png`, `docs/phase4-after-link-drop.png`, `docs/phase4-tv-idle.png` | Emulator evidence captures without pairing credentials. |

## Remaining gate and manual test

1. Configure an Android-restricted YouTube Data API key through the existing local build mechanism, without committing it or showing it in logs. Find three distinct, currently eligible karaoke videos; do not treat metadata filtering as human approval.
2. Install the resulting phone APK with `adb -s emulator-5556 install -r ...` and the TV APK with `adb -s emulator-5554 install -r ...`. Run `tools/pair-emulators.ps1 -TvSerial emulator-5554 -PhoneSerial emulator-5556` after the bridge forwards are set.
3. Add three eligible songs in order, start the first, and leave the TV emulator visible. Observe actual video frames and personally confirm audio for all three. Let each IFrame reach its actual `ended` event; verify the next song loads once without phone input, in order. Check pause/seek, Skip, removal, clear, and reconnect during the run.
4. If the emulator remains silent, test on the physical TV when available. Do not count the IFrame `playing` state or advancing time as audible proof.

Phase 4 is not fully accepted until the three-song audible sequence has been witnessed. One end-to-end controlled socket recovery during playback passed. No TV-side catalog allowlist or durable session storage was added; those remain separate architecture decisions.
