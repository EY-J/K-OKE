# Phase 5 — phone remote control

**Status (2026-11-20): IMPLEMENTED; CORE CONTROLS VERIFIED ON PAIRED EMULATORS.** This report tracks the search-only phone remote and paired Android TV controls. The existing authenticated WebSocket protocol remains version 1; the official YouTube IFrame player, QR pairing, karaoke-only search filter, and SQLite queue checkpoint remain in use.

## Scope and acceptance

- Public phone UI is search-only. No traditional songbook, permanent song numbers, category browser, or suggestions appear. Historical approval records remain in SQLite and can still make a matching search result eligible.
- Complete Play/Pause, Next, relative seek in both directions, replay, Stop, upcoming removal/clear, TV status, and error feedback. Current-song commands must be tied to the current playback ID so a delayed command cannot act on the next song.
- Test controls on paired emulators, including loading and transitions. Record actual observed results; IFrame state does not prove audible sound.

## Audit baseline

Play Now, Add to Queue, Remove, Clear, Skip, automatic next on tagged `ended`, playback status, and TV focus already exist. Play/Pause and absolute seek already exist in the phone's test panel and TV's authenticated command handler. Replay and a user-facing Stop are missing. The existing `playback.command` lacks a playback ID guard. The phone UI still shows permanent numbers for approved search results and queue entries; the TV has a Songbook placeholder tile. Volume and mute support need platform and device review before implementation.

## Implementation

The phone now shows Play/Pause, relative ±10 second Seek, Replay, Next, and Stop beside the current video's TV-reported state and clock. Buttons are disabled when the matching player is not ready. Next uses the existing Skip behavior; Stop ends current playback while leaving upcoming entries untouched. When a song ends naturally, the phone retains its last completed metadata and can replay it after the queue reaches IDLE. This optional metadata is stored in the existing `queue_session` JSON payload, so older SQLite rows remain readable and schema version 9 is unchanged. Replay rechecks current eligibility.

For current-song controls, `playback.command` includes `playback_id`. The TV rejects stale IDs before acting; the existing session authentication, unique command acknowledgments, and bounded command-ID deduplication still apply. The phone permits one remote command at a time, waits for its acknowledgment, and relies on subsequent TV `playback.status` for the displayed state. It does not infer audible output from a playing flag. Seek is bounded by the TV-reported duration and requires a matching playback ID and video ID. A delayed acknowledgment for the previous song cannot update the new song's controller state. TV `replay` uses the existing official IFrame `seekTo` and `playVideo` calls; the Media3 test tone route remains. The older test-playback panel's untagged Play/Pause/seek controls are disabled while a public karaoke song is active; they remain available for the test tone when no song is active.

Search results and queued entries no longer show permanent editorial song numbers. The TV's former Songbook, Categories, and Recently played placeholders now direct users to phone search, queue, and remote controls. Historical SQLite approval rows and numbers are preserved internally under [ADR-013](adr/ADR-013-search-only-remote.md); no browsable catalog or new numbered-song workflow was added.

## Volume and mute decision

The [official YouTube IFrame API](https://developers.google.com/youtube/iframe_api_reference) provides player-local volume and mute methods. Android's [AudioManager](https://developer.android.com/reference/android/media/AudioManager) also exposes stream volume, but `setStreamVolume` has no effect on fixed-volume devices and can be constrained by notification policy. The Xiaomi TV stick and HDMI output path have not been tested physically, and earlier emulator audio sessions were intermittent. Phase 5 therefore does not add phone volume or mute controls without evidence that they reliably affect the actual output. The visible YouTube player and TV's own volume controls remain available.

## Build and automated validation

`flutter analyze --no-pub`: PASS, no issues after the final test-panel guard. `flutter test --no-pub -r compact`: PASS, 65 tests. Focused tests cover rapid Play/Pause guard, seek bounds, delayed acknowledgment after a song transition, Stop retaining upcoming songs, Replay after a natural end, and SQLite checkpoint restore. `tv_app/.\gradlew.bat :app:assembleDebug --offline --quiet`: PASS after the final TV changes. `tools/build-mobile-with-youtube.ps1`: PASS after the final mobile change with the existing Git-ignored key configuration; its output did not disclose the key. Both debug APKs were installed with `adb install -r`, without uninstalling or clearing app data. The final phone APK re-paired successfully and displayed Bahay Kubo as the TV's current video; final phone state (historical screenshot excluded from public repository). TV: `emulator-5554`; phone: `emulator-5556`.

## Paired-emulator results

| Check | Result | Evidence |
| --- | --- | --- |
| QR pairing and authenticated control | PASS | Existing `pair-emulators.ps1` completed; phone showed connected and TV displayed Harana Totoy Bibo. A transient TV server startup failure after install required Activity relaunch before pairing. |
| Search-only result and Play Now | PASS | Searching `Totoy` showed approved Totoy Bibo and filtered live karaoke results without permanent song numbers. Play Now displayed the actual YouTube video on TV. Phone search (historical screenshot excluded from public repository), TV frame (historical screenshot excluded from public repository). |
| Play/Pause and repeated presses | PASS | TV status changed from playing at 0:21 to paused; rapid extra taps left a single paused state, and a subsequent tap resumed playback at 0:27. |
| Seek forward and backward | PASS | While paused, `+10s` changed 1:17 to 1:27; `-10s` changed 1:27 back to 1:17. |
| Replay current song | PASS | Replay from paused 1:17 restarted Totoy Bibo and returned TV status to playing at 0:04. |
| Replay after natural completion | PASS | Totoy Bibo ended naturally and the phone showed `Last completed: Totoy Bibo`; Replay last song loaded it again and showed playing at 0:07. |
| Next during playback | PASS | With Zombie queued, Next replaced Totoy Bibo with the approved KaraokeyTV Zombie video. The phone showed Zombie playing at 0:00/5:31 and the upcoming queue became empty. Before (historical screenshot excluded from public repository), after (historical screenshot excluded from public repository). |
| Stop with upcoming song | PASS | With Zombie active and Bahay Kubo upcoming, Stop removed active playback while the phone still showed `PHONE QUEUE (1)` and Bahay Kubo. Stop result (historical screenshot excluded from public repository). |
| Clear upcoming | PASS | Clear upcoming changed `PHONE QUEUE (1)` to `PHONE QUEUE (0)` without changing the approved catalog or pairing. |
| Temporary TV control-link loss | PASS | During Bahay Kubo playback, TV's Test reconnect action dropped and restored the control link. TV reported one recovered session and continued displaying lyric frames; phone returned to connected with Bahay Kubo current. TV after recovery (historical screenshot excluded from public repository). |
| Phone process exit and relaunch | PARTIAL | Returning the phone to Android Home and relaunching it required a fresh QR handshake. Existing pairing helper restored connection without clearing data; phone then displayed TV's current Zombie playback. Automatic re-pair across complete process exit is not implemented. |
| Commands during loading and rapid transition | NOT TESTED on emulator | Controller unit tests cover delayed acknowledgments and the one-command guard. A live loading-window race was not captured reliably. |
| Video frames and timed lyrics | PASS | TV screenshots show Harana Totoy Bibo and Ang Karaoke Kho Bahay Kubo frames, including Bahay Kubo timed lyrics. Bahay Kubo frame (historical screenshot excluded from public repository). |
| Audible output in this Phase 5 run | NOT VERIFIED | Visible video and `playing` status alone do not prove sound. Earlier Phase 4.1 human-confirmed audio is recorded in that phase's report, not reused as Phase 5 evidence. |
| Physical Android TV | NOT TESTED | No physical device was available through ADB for this run. |

The phone's Android Back action from the app can exit the process. That is distinct from the temporary TV socket drop. After a full phone process exit, use the QR pairing flow again; in the emulator, the existing helper is `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\pair-emulators.ps1 -TvSerial emulator-5554 -PhoneSerial emulator-5556`. A running video can continue on TV while the phone is re-paired.

The TV's first launch immediately after APK installation once had no listening pairing socket. Relaunching `com.koke.tv/.MainActivity` restored it. Investigate this startup race if it repeats on physical TV.

## Changed files

Created `docs/40-REMOTE-CONTROL-FUNCTIONALITY.md`, `docs/adr/ADR-013-search-only-remote.md`, and the linked Phase 5 emulator screenshots. Modified `mobile_app/lib/feasibility/connection.dart`, `mobile_app/lib/main.dart`, `mobile_app/lib/songbook/songbook_controller.dart`, `mobile_app/lib/songbook/songbook_section.dart`, `mobile_app/lib/songbook/session_queue_store.dart`, `mobile_app/test/songbook_queue_test.dart`, `mobile_app/test/songbook_section_test.dart`, `mobile_app/test/queue_persistence_test.dart`, `tv_app/app/src/main/java/com/koke/tv/MainActivity.kt`, `tv_app/app/src/main/java/com/koke/tv/PairingServer.kt`, `shared/PROTOCOL-DRAFT.md`, `docs/04-DATABASE-DESIGN.md`, `docs/05-API-AND-COMMUNICATION.md`, `docs/adr/ADR-011-karaoke-only-catalog.md`, `docs/adr/README.md`, `README.md`, `PROJECT_STATUS.md`, and `CHANGELOG.md`.
