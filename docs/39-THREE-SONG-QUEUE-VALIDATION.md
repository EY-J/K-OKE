# Phase 4.1 — three-song queue validation

**Status (2026-11-20): PASSED ON PAIRED EMULATORS FOR THE TESTED THREE-SONG RUN.** Queue persistence, three owner-approved songs, and a key-retaining mobile build are implemented. `0001 Totoy Bibo`, corrected `0002 Zombie`, and `0003 Bahay Kubo` played in that order after real IFrame endings, without Skip. Each displayed actual lyric frames and had owner-confirmed audible backing during this run. The phone and TV finished with no upcoming songs and the TV returned to IDLE. Physical TV behavior remains untested.

## Requirements and existing evidence

- Keep the phone as queue/catalog authority, the TV as the authenticated playback/display device, and the official YouTube IFrame player unchanged.
- Preserve approved `0001 Totoy Bibo`, permanent numbering, private candidates, and immutable approval events. An API result alone never creates an approval.
- Persist current and upcoming queue metadata, playback ID, revision, and recently handled terminal IDs in the existing phone SQLite database. Save revisions atomically; reject malformed state and recheck playback eligibility after restart. Do not store media or the API key.
- Demonstrate three distinct owner-approved karaoke songs playing in order through actual IFrame `ended` events, with visible frames and owner-confirmed audible backing for every song. Check phone/TV current and upcoming entries and one controlled reconnect. A synthetic test or manual Skip cannot satisfy this gate.

On 2026-11-19, the key-configured installed phone APK used the existing private YouTube Data API workflow. It saved ten metadata-screened candidates for each of two searches; `videos.list` screening and the official TV IFrame preview were used. The owner later asked the agent to create a local build configuration from the key present only in the previously installed APK. The resulting Git-ignored file was created without printing or committing the key.

| Candidate | Discovery and TV evidence | Human decision |
| --- | --- | --- |
| `aS2mCYOo12k` — mistyped Zombie ID with capital **O** | Earlier approval used this string. Two public IFrame loads returned error `150`. The live Data API result actually spelled the corresponding position with a **zero**. | Migration 6 retains its immutable approval event; migration 7 marks this video unavailable. The permanent song number `0002` is retained. The failure was an ID transcription error, not proof the creator disallowed the actual KaraokeyTV upload. |
| `aS2mCY0o12k` — KaraokeyTV, Zombie with **zero** | Rediscovered through the private Data API workflow. Exact ID preview played visible video with a 331.8-second duration. The owner personally confirmed audible karaoke backing and readable timed lyrics for this corrected ID. | Owner separately approved this exact ID as the playable replacement for song `0002` on 2026-11-20. Migration 9 adds a new immutable approval event and available video, retaining the former ID's history. |
| `gKQSNuRQZJ0` — Ang Karaoke Kho, Bahay Kubo | Private Data API result, TV preview with visible timed lyric frames, about 112.2-second duration, and owner-confirmed audible backing. | Owner separately approved this exact ID as public song `0003` on 2026-11-20. Migration 8 records its immutable approval event. The installed public songbook played it with visible frames and owner-confirmed sound, then the TV reached IDLE after its natural end. |

The developer preview can leave the surrounding TV `Now Playing` title from the prior queued song while loading a raw preview ID. Use the IFrame title and exact video ID to identify the preview. This display mismatch does not establish a catalog or queue transition.

## Queue persistence implementation

Schema version 9 is implemented. Migration 5 adds a singleton `queue_session` metadata checkpoint to the existing `koke_catalog.db`: monotonic revision, current/upcoming entries, playback ID, handled terminal IDs, and update time. Migration 6 records the original `0002` approval; migration 7 marks the mistyped video unavailable; migration 8 adds owner-approved `0003`; migration 9 adds the corrected owner-approved video to existing `0002`. Song `0001`, all private candidates, old video rows and immutable verification events are preserved. The queue stores no media or API key.

The phone loads the checkpoint before showing queue controls. Malformed entries, invalid IDs, capacity overflow, and duplicate queue IDs fail closed. Approved records and automatically filtered live results are rechecked before replay after reconnect. Mutations are saved before publishing the TV snapshot; save failures are surfaced. Tests cover v4 and installed-v6 upgrades, preserved song numbers and approval history, on-disk reopen, terminal dedupe, stale revision rejection, and malformed checkpoint recovery. A queued `0002` entry survived a real phone force-stop/relaunch and was mirrored to the TV after re-pairing. In a second test, the phone was force-stopped while `0001` played with `0002` upcoming. The on-device SQLite checkpoint retained current `0001`, its playback ID, and upcoming `0002`. The phone showed the upcoming entry before re-pairing; after the TV app was restarted and the existing QR helper paired them, both devices showed `0001` current and `0002` next, and the TV replayed `0001` from the beginning. Playback-position recovery was not tested. A narrow process-death window exists between a TV load acknowledgement and the next phone checkpoint; this needs a focused recovery test before production use.

## Local key-retaining build

`tools/build-mobile-with-youtube.ps1` reads `mobile_app/.env.youtube.json`, which `.gitignore` excludes, validates `YOUTUBE_API_KEY`, and passes it to Flutter through `--dart-define`. The owner asked the agent to create this file from the key present only in the previously installed APK. It was created without printing or committing the key. The script suppresses child build output because the Windows Gradle wrapper otherwise echoes a reversibly encoded Dart define; on success it prints only the APK path. A missing or empty key stops the build.

From the repository root, run `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-mobile-with-youtube.ps1`. Keep `.env.youtube.json` local and private. The resulting APK is `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`.

## Test status

The installed v9 phone APK and unchanged TV APK were paired as `emulator-5556` and `emulator-5554`. The public songbook queued all three approved entries. No Skip or synthetic end event was used during this run.

| Natural run step | TV evidence | Phone/TV queue evidence | Human audio check |
| --- | --- | --- | --- |
| `0001 Totoy Bibo` — `zF0fItihuAo` | Timed lyric frames and IFrame playback; natural end advanced to `0002` | `0001` current; `0002`, `0003` upcoming in that order | Owner confirmed audible backing in this run. |
| `0002 Zombie` — `aS2mCY0o12k` (zero) | Timed lyric frames and IFrame playback; natural end advanced to `0003` | `0002` current; `0003` only upcoming | Owner confirmed audible backing in this run. |
| `0003 Bahay Kubo` — `gKQSNuRQZJ0` | Timed lyric frames and IFrame playback; natural end returned TV to NO MEDIA / IDLE | `0003` current with no upcoming, then phone queue 0 and TV UP NEXT 0 | Owner confirmed audible backing in this run. |

| Check | Status | Evidence / limit |
| --- | --- | --- |
| Private live discovery and exact TV previews | PASS | The existing Data API workflow returned public/embeddable metadata for the exact corrected Zombie and Bahay IDs; TV IFrame previews showed real frames. Metadata alone was not used for approval. |
| Zombie content, audio and corrected-ID approval | PASS | Owner confirmed backing and timed lyrics for `aS2mCY0o12k`, then separately approved it for existing `0002`. |
| Bahay Kubo content, audio, approval and public playback | PASS | Owner confirmed backing and timed lyrics, separately approved `0003`, and confirmed audio during public playback; TV showed frames and reached IDLE after its natural end. |
| Three-song natural completion, order, final IDLE | PASS on emulators | `0001` displayed lyric frames with two upcoming and owner-confirmed sound; its natural ending started `0002`. `0002` displayed lyric frames with one upcoming and owner-confirmed sound; its natural ending started `0003`. `0003` displayed lyric frames with none upcoming and owner-confirmed sound; its natural ending left TV at NO MEDIA / IDLE and phone queue at 0. No Skip was used. The exact corrected `0002` ID was loaded. |
| Queue synchronization and terminal deduplication | PASS for observed run | Current and upcoming titles matched on phone and TV at each transition; queue counts went 2, 1, 0 and then final IDLE. No duplicate or skipped song appeared. Unit tests exercise repeated terminal IDs; the emulator run did not artificially inject a duplicate event. |
| Controlled socket disconnection and reconnection | PASS on emulators | With `0001` playing and `0002` next, TV Test reconnect dropped the control link. Both apps returned to connected with recovered sessions 1. TV playback progressed from 26.7 to 51.7 seconds with the same video ID; both devices still showed exactly one upcoming Zombie entry. |
| Queue persistence after phone process death | PASS for metadata and replay after re-pair | A queued `0002` survived one force-stop/relaunch. In a second test, the phone checkpoint retained current `0001`, playback ID, and `0002` next. After TV app restart and QR re-pair, TV replayed `0001` from 0 with `0002` next. Exact-position resume and uninterrupted playback through phone process death were not demonstrated. |
| Schema migration and queue checkpoint tests | PASS | v4-to-v9 and installed-v6-to-v9 upgrades preserved numbers and events, made the mistyped ID unavailable, added the corrected ID and `0003`, and covered checkpoint reopen, terminal IDs, stale revision, malformed state. |
| Flutter analysis and all tests | PASS | `flutter analyze --no-pub` found no issues; all 62 Flutter tests passed on 2026-11-20. |
| TV debug build | PASS from prior run | Unchanged TV Gradle `assembleDebug` passed on 2026-11-19; no TV source changed here. |
| Mobile debug build with retained API key | PASS | Key-safe script built the mobile debug APK on 2026-11-20; the key was not printed. |
| Updated APK install, migration, and live search on phone emulator | PASS for install/search | `adb install -r` succeeded without clearing data. Public search returned `0001`, corrected `0002`, and `0003` as human-approved; live Data API results also appeared through the retained key. |
| Emulator pairing after 2026-11-20 restart | PASS after recovery | TV `emulator-5554` and phone `emulator-5556` paired through the existing QR helper. After phone force-stop, TV server had one transient bind failure (`SERVER ERROR` / port 8765 refused); a second TV app restart restored the server and pairing passed. No app data was cleared. |
| Mistyped capital-O Zombie ID | FAIL, retained as unavailable | Two public IFrame loads returned `150`; a private Data API search exposed the zero/O transcription error. Migration 7 removes this exact ID from public eligibility while preserving its approval event. |
| Corrected zero-containing Zombie ID | PASS for preview and public queue run | Official TV IFrame preview showed real frames and 331.8-second duration; owner confirmed backing and lyrics and separately approved it. The same ID played as the second song in the automatic run, with owner-confirmed audio, and ended naturally. |
| Physical TV | NOT TESTED | No physical device connected. |

## Remaining limits and next check

The emulator acceptance run is complete. A physical Android TV remains unavailable. Queue replay after process death was observed with both apps restarted and re-paired, but exact-position resume and automatic advancement while the phone is absent are unverified. Investigate the narrow acknowledged-load-to-checkpoint crash window and the transient TV WebSocket bind failure observed after one earlier app restart before treating recovery as production ready. YouTube availability, embedding, and emulator audio can change between sessions; this run establishes only the exact IDs and devices tested.

Screenshots from the automatic run: song 0001 with two upcoming, song 0002 timed lyrics, phone current 0002 and upcoming 0003, song 0003 timed lyrics, TV final IDLE, and phone final empty queue. Recovery evidence: TV before controlled reconnect, TV after controlled reconnect, phone after controlled reconnect, SQLite-restored upcoming entry, and TV replay after re-pair. Candidate review evidence: corrected Zombie ID preview, Bahay private preview, and Bahay public playback. The original mistyped Zombie search is historical and does not establish that ID was playable.

## Files changed

Created `mobile_app/lib/catalog/migration_005.dart`, `migration_006.dart`, `migration_007.dart`, `migration_008.dart`, `migration_009.dart`, `mobile_app/lib/songbook/session_queue_store.dart`, `mobile_app/test/queue_persistence_test.dart`, `tools/build-mobile-with-youtube.ps1`, this report, and the linked evidence screenshots. Modified `mobile_app/lib/catalog/catalog_database.dart`, `mobile_app/lib/catalog/migration_001.dart`, `mobile_app/lib/main.dart`, `mobile_app/lib/songbook/session_queue.dart`, `mobile_app/lib/songbook/songbook_controller.dart`, `mobile_app/test/catalog/catalog_migration_002_test.dart`, `mobile_app/test/catalog/catalog_repository_test.dart`, `mobile_app/test/songbook_queue_test.dart`, `docs/04-DATABASE-DESIGN.md`, `README.md`, `PROJECT_STATUS.md`, and `CHANGELOG.md`. The local `mobile_app/.env.youtube.json` is Git-ignored and contains a secret; it is not a repository deliverable. No TV source, WebSocket protocol, search filter or audio code changed.
