# Phase 2 — Totoy Bibo pilot review and playback gate

**Song:** Totoy Bibo — Vhong Navarro. **Category:** OPM. **Permanent number:** `0001`, first reserved after the project owner's approval of `ki6GPleDNPg` on 2026-11-18. **Current public video:** Harana Karaoke `zF0fItihuAo`, explicitly approved by the owner for the existing number after renewed picture, timed-lyrics, backing-track, audio, and TV control review. SQLite migration 4 records this second immutable approval and makes Harana available. Global's earlier video remains approved in the review history but unavailable after repeatable IFrame error `150`.

## Candidate discovery and human review

The previously installed, key-configured YT-02 phone APK ran the existing YouTube Data API `search.list` with a karaoke query and `videoEmbeddable=true`; no key was printed or copied. It returned the two candidates below. Both IDs were sent through the existing authenticated phone–TV connection to the official YouTube IFrame player on a visible TV emulator. The earlier search capture (historical screenshot excluded from public repository), Global TV frame (historical screenshot excluded from public repository), and Harana TV frame (historical screenshot excluded from public repository) document the result. An ordinary audio upload was excluded.

| ID / channel | Observed title | Review evidence | Decision |
| --- | --- | --- | --- |
| [`ki6GPleDNPg`](https://www.youtube.com/watch?v=ki6GPleDNPg), Global KaraokeyTV | TOTOY BIBO - Vhong Navarro (Karaoke Version) | Picture and timed lyrics appeared in the TV IFrame; project owner personally confirmed karaoke backing track and audible sound. The owner explicitly approved this exact ID for public song `0001` on 2026-11-18. | Human approval recorded; currently unavailable after repeatable TV embed error `150`. |
| [`zF0fItihuAo`](https://www.youtube.com/watch?v=zF0fItihuAo), Harana Karaoke | Totoy Bibo KARAOKE &#124; Vhong Navarro ⭐ BEST | Picture and timed lyrics appeared in the emulator. After an audible test-tone control and emulator reboot, the project owner confirmed Harana's backing track. Play, pause and forward seek worked. Lyric frame (historical screenshot excluded from public repository). | Owner explicitly approved this exact ID for existing song `0001`; migration 4 makes it the available public video. |
| [`eC4rkhumc-I`](https://www.youtube.com/watch?v=eC4rkhumc-I), CoverStudio | Totoy Bibo - Vhong Navarro (KARAOKE VERSION) | Found from the creator's YouTube page. The official TV IFrame displayed a karaoke style video with changing lyrics and reported playback; the project owner reported silence. Lyric frame (historical screenshot excluded from public repository). Its current Data API details were not checked. | Observed candidate only; no public approval or phone database row. |

The earlier IFrame playback and live search indicate the Global ID was playable at review time. After restarting the TV app and installing the current catalog build, the TV displayed “Video unavailable” and reported “Video owner does not allow embedding (150)” on the first public Play Now attempt and on one controlled retry. The blocked TV capture (historical screenshot excluded from public repository) shows the actual state. The [official IFrame API sample](https://www.youtube.com/watch?v=M7lc1UVf-VE) played in the same TV app between those attempts, so the current failure is specific to the Global candidate or its YouTube delivery conditions; the provider's underlying reason is unconfirmed. An acknowledged WebSocket command was not counted as successful playback.

Independent current `videos.list` public, embedding and Philippines restriction fields were **not checked**: the current workspace has no local API key file. The old installed APK could run search, but its key was neither extracted nor reused. YouTube playback permission can change; this pilot demonstrates why metadata and one successful session cannot permanently guarantee playback.

The early Harana and CoverStudio silent results were not used to infer that either upload lacks sound. The TV emulator reported its music stream as unmuted at volume 15. A control run of YouTube's official sample `M7lc1UVf-VE` in the same session reached IFrame `PLAYING` with advancing time, but the project owner heard no sound. That pointed to the emulator or PC audio path for that session. CoverStudio is not added to the phone's private SQLite table because it has no confirmed audible backing and no current `videos.list` check.

**Audio-path recheck:** The project owner reported that the official sample was silent too. Both emulators were rebooted without clearing data. The phone emulator initially stopped answering ADB shell during reboot and was relaunched from its existing `Medium_Phone` AVD; both devices then completed boot, the ADB bridge and QR pairing passed, and the project owner heard the generated 30-second phone test tone. With that audible control, Harana's exact ID played again in the official TV IFrame and the project owner confirmed hearing its karaoke backing track. TV local controls paused at about 74.6 seconds, sought forward to about 79.6 seconds while paused, and resumed playing. This later run supersedes the earlier *silent-session observation* for Harana audio. CoverStudio was not retested after the audio path recovered.

## Data and implementation

Migration 2 records the owner-approved song, OPM category, both candidate IDs, and an immutable approval event with reviewer, date and picture/audio/backing/embedding checks. It assigns integer `1` and the interface formats permanent numbers as four digits. Migration 3 records Global's subsequent failure by setting its `available` field to `0`. Migration 4 records the owner's separate explicit approval of Harana, changes that private candidate to approved, and adds its available karaoke-video row for the same song. It preserves Global's event and permanent number. Public queries and queue/play eligibility require `available=1`; only Harana is currently eligible for `0001`.

The phone's approved SQLite catalog is searched first, so a valid locally approved entry is findable without a Data API key; online discovery remains available when a properly restricted key is configured. The developer-only candidate review view uses the existing API client and `videos.list` to check public, embedding and Philippines metadata, saves candidates privately, and previews through the existing paired `youtube.load` command. A manual observed-metadata fallback is private and cannot overwrite an already reviewed ID. No title, channel, or API result can auto-approve a video. The TV IFrame player, QR/WebSocket protocol, and Media3 test tone were unchanged.

Before error `150` was reproduced, the intermediate version 2 phone build found `Totoy Bibo` (historical screenshot excluded from public repository), added it to the session queue, and got a TV command acknowledgement. The TV did **not** play that attempt. After migration 3, the fail-closed phone capture (historical screenshot excluded from public repository) showed the empty result and queue. With migration 4, the updated phone APK was installed with `adb install -r`, preserving app data, and the emulators were paired again through the QR helper. The public search (historical screenshot excluded from public repository) found one approved result, the queue (historical screenshot excluded from public repository) accepted it, and TV playback (historical screenshot excluded from public repository) displayed timed lyrics for Harana's exact ID with a 249.4-second IFrame duration. The project owner personally confirmed audible karaoke backing during this public-songbook playback. The final APK has no API key, so live Data API discovery is unavailable in that installed build; the source integration remains.

## Validation

| Check | Result |
| --- | --- |
| Existing Data API search in older key-configured phone build | PASS: both candidate IDs returned; no key exposed |
| Owner review of Global backing, picture, lyrics and sound | PASS for the earlier visible TV session; not a current-playback claim |
| Owner review of Harana backing, picture, lyrics and sound | PASS after emulator reboot and audible test-tone control; earlier silent runs were inconclusive |
| Owner review of CoverStudio sound | NOT VERIFIED; owner reported silence |
| Harana TV play, pause and forward seek | PASS on visible TV emulator after reboot |
| Explicit public approvals | PASS: owner approved Global `ki6GPleDNPg` for `0001`, then specifically approved Harana `zF0fItihuAo` for the same song after Global failed |
| Fresh SQLite v4, v1→v4 and installed v3→v4 migration | PASS in tests; two immutable approval events and video rows, Global unavailable, Harana available, number `0001` retained |
| Approved phone search and queue before error | PASS in intermediate v2 build; TV command acknowledged, playback failed |
| Public songbook and queue with migration 4 | PASS: installed v4 phone build finds only Harana as `0001`, adds it to queue and sends it to TV |
| Current TV playback of Global ID | FAIL: IFrame error `150` on two loads; no current sound/picture proof |
| Current TV playback of Harana from public songbook | PASS for authenticated phone command, actual video frames, changing lyrics and 249.4-second reported duration on visible TV emulator |
| Current-session Harana sound after public launch | PASS: project owner personally confirmed hearing the karaoke backing through the PC speakers during this public playback |
| Control TV playback with official sample | PASS for IFrame playing state and advancing time in the same TV app; actual sound was not separately checked in this control run |
| `videos.list` status/region details in current build | NOT TESTED: no local API key file |
| Flutter analysis and tests | PASS: no issues; 35 tests passed |
| Mobile and TV debug builds | PASS: v4 mobile APK built and installed; unchanged TV Gradle debug build had passed earlier |
| Physical Android TV | NOT TESTED |

## Files and evidence

Phone source across this pilot: `mobile_app/lib/catalog/candidate_discovery.dart`, `candidate_review_section.dart`, `catalog_database.dart`, `migration_001.dart`, `migration_002.dart`, `migration_003.dart`, `migration_004.dart`, `mobile_app/lib/main.dart`, `mobile_app/lib/songbook/songbook_controller.dart`, and `songbook_section.dart`. Tests: `mobile_app/test/catalog/candidate_discovery_test.dart`, `catalog_migration_002_test.dart`, `catalog_repository_test.dart`, `mobile_app/test/songbook_queue_test.dart`, and `songbook_section_test.dart`. Emulator QR tooling: `tools/pair-emulators.ps1` and `tools/DecodeQr.java`. Documentation: this report, `README.md`, `PROJECT_STATUS.md`, `CHANGELOG.md`, and `docs/33-KARAOKE-CATALOG-FOUNDATION.md`. Evidence screenshots are under `docs/screenshots/phase2-*.png`. No TV application source was modified.

The ignored local file `prototypes/phase-2/totoy-bibo-review.db` was an isolated preapproval staging database with two pending rows and no public entry. It is not the installed phone's database and is superseded by the phone's version 4 migration. No media file was downloaded or bundled.

## Next gate

The emulator pilot now has one playable approved ID for `0001`. Before relying on it beyond this proof, check current `videos.list` public/embedding and Philippines restriction fields with a locally configured Android-restricted key, recheck availability periodically, and verify the same phone-to-TV flow on the physical Xiaomi stick. YouTube owners can change embedding or availability; the catalog must continue to hide any failing ID while retaining its song number and review history. Stop here pending approval for the next content milestone.

For a manual repeat, launch the existing TV and phone emulators, run `tools/emulator-bridge.ps1` with their current ADB serials, and pair through the TV QR or `tools/pair-emulators.ps1`. On the phone, search the public K-OKE Songbook for **Totoy Bibo**, confirm `0001` lists **Harana Karaoke**, choose **Add to Queue**, then **Play Now**. On the TV, verify the exact video ID `zF0fItihuAo`, visible timed lyrics and audible backing through the selected output device. The owner confirmed sound for the current public run; a repeat remains useful after changing devices or audio routing. For physical compatibility, repeat on the Xiaomi stick and record picture, sound, remote controls, pause, seek and reconnect behavior before making any device claim.
