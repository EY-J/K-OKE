# Phase 7 — search and playback reliability

**Status (2026-11-21): IMPLEMENTED WITH OPEN DEVICE VALIDATION.** Search and queue safeguards are implemented and fixture-tested. The changed APKs built and installed without clearing data. A live `Zombie` search returned karaoke-filtered results on the phone; the human-approved result started on the TV with visible advancing frames. The owner reported silence immediately after the APK update. Both emulators were restarted with preserved data and automatically reconnected; the owner then confirmed Zombie's backing track was audible during recovered playback and again during replay from the final phone APK. This report does not treat IFrame `playing` as audible proof.

## Audit and changes

The existing phone already expanded ordinary titles, avoided duplicate search terms, deduplicated video IDs, used Android-restricted Data API headers, filtered obvious non-karaoke titles, checked `videos.list` public/embeddable/Philippines status, and revalidated live hits before queueing or playback. Human-approved SQLite entries remain distinct from automatically filtered session results. The existing TV already reported IFrame errors 2, 5, 100, 101 and 150 and API readiness failures; the phone already ignored repeated terminal events by playback ID and advanced to the next queue entry. Secure saved pairing, bounded reconnect, and SQLite queue checkpoints were reused.

This phase changes only missing failure paths:

- A new search can supersede a slow earlier query. Repeated taps on the same in-flight query are ignored. Generation checks run after both API work and local exclusion checks, so a stale response cannot replace a newer result.
- An automatic hit still needs an explicit karaoke/videoke/minus-one title and matching query words. The screen now also rejects obvious ordinary lyric-video titles and reaction/live-performance/vlog channel labels. Metadata is **not** content verification. Google relevance order is retained among eligible automatic hits; human-approved matches appear first. The existing ten-ID details batch, public/embeddable/region checks, and distinct automatic-result label remain.
- Search and `videos.list` errors use one key-safe classifier, including Android-app key restriction, quota, and rate-limit reasons. Network I/O failures receive a short user-facing message without provider response bodies or API-key URLs.
- A search no longer rechecks or mutates the current queue. Queue revalidation gathers unavailable entries before removal, and a transient API/network failure keeps the upcoming queue. During saved-session recovery, a failed current-video recheck keeps the current playback ID and queue; only an actual ineligible result triggers removal.
- A TV `error` records the failed entry and reason in phone session memory and shows them above Now Playing. Playback-ID terminal deduplication still ensures one advancement. The existing next-song eligibility check and authenticated snapshot keep the remaining queue intact. This failure record is session-only and does not add a SQLite migration.
- The TV now reports an explicit playback error if a newly loaded YouTube video remains loading/buffering/cued for 45 seconds. The timer is scoped to its video and playback ID, canceled on play/pause/end/error/stop/destroy, and cannot fail a later song. IFrame error 101/150 mapping and the official player remain unchanged. An autoplay block still instructs the user to use the visible YouTube controls instead of silently skipping.

The IFrame API cannot measure acoustic output. Its volume, mute and playing state are diagnostics, not a way to detect a silent emulator or an audio initialization failure that reports no player error. No audio rendering, volume, focus, WebView recreation, or IFrame page code was changed.

## Validation

| Check | Result |
| --- | --- |
| Ordinary-title expansion, keyword suppression, strict filtering, duplicate IDs, public/embeddable/region details | PASS in existing and extended Flutter fixtures |
| Slow older search vs newer result; same-query duplicate guard | PASS in controller tests |
| Missing/invalid/restricted API key, quota, malformed response, network failure | PASS in local API fixtures; live key remains private |
| Temporary queue recheck failure and recovery recheck failure preserve entries | PASS in controller tests |
| Error 150 failure record, duplicate terminal suppression, next load and third-entry preservation | PASS in controller test; actual error 150 on final APK NOT RETESTED |
| TV 45-second stalled-load watchdog | TV debug build PASS; timeout path not induced on emulator |
| Flutter analysis and full suite | PASS: no analysis issues; 75/75 Flutter tests |
| TV and key-configured mobile debug builds | PASS; installed with `adb install -r` on `emulator-5554` and `emulator-5556` |
| Saved pairing after both AVDs restarted | PASS: both UIs showed connected, without new QR; ADB forwards restored |
| Final mobile APK after recovery fix | PASS: rebuilt with key-safe script, installed with `adb install -r`, reconnected without QR; replayed Zombie with visible advancing frames. The owner confirmed audible backing on this replay. TV replay (historical screenshot excluded from public repository). |
| Final APK phone remote | PASS: Pause showed `paused` at 2:35, +10 seconds showed 2:45 while paused, then -10 seconds and Play restored `playing` with advancing time. Paused (historical screenshot excluded from public repository), forward seek (historical screenshot excluded from public repository), resumed (historical screenshot excluded from public repository). Replay from the persisted last-completed Zombie entry loaded the same video on TV. Next/Stop and a full three-song queue were not rerun in this phase. |
| Live `Zombie` search on installed phone | PASS: seven eligible results shown, including one human-approved entry; phone screen (historical screenshot excluded from public repository) |
| Approved Zombie Play Now on installed TV | PASS for video and reported playback; TV frame (historical screenshot excluded from public repository) |
| Audible Zombie after APK update | FAIL by owner report despite visible video |
| Audible Zombie after data-preserving emulator restart | PASS for this session: owner personally heard its backing track; advancing TV frame (historical screenshot excluded from public repository) |
| Physical TV and three-song audible run on final APKs | NOT TESTED in this phase |

The pre-restart silent video did not establish an application audio regression. In the restarted run, Logcat showed WebView 157.0.8103.50, hardware acceleration enabled, 500 × 281 CSS-pixel IFrame, IFrame volume 100, unmuted, Android music volume 12/15, and active music playback. This is diagnostic state, not sound proof. The owner’s listening result is authoritative. The [Phase 6.1 report](42-AUDIO-CONTINUITY-AND-PLAYBACK-RELIABILITY.md) records earlier intermittent silence across both Media3 and YouTube, plus an audible unchanged-code transition after a prior emulator restart.

## Exact files

Modified: `mobile_app/lib/songbook/live_karaoke_search.dart`, `mobile_app/lib/songbook/songbook_controller.dart`, `mobile_app/lib/songbook/youtube_search_api.dart`, `mobile_app/lib/songbook/songbook_section.dart`, `mobile_app/test/live_karaoke_search_test.dart`, `mobile_app/test/songbook_queue_test.dart`, `mobile_app/test/youtube_search_api_test.dart`, `tv_app/app/src/main/java/com/koke/tv/MainActivity.kt`, `README.md`, `PROJECT_STATUS.md`, and `CHANGELOG.md`.

Created this report and `docs/screenshots/phase7-tv-after-install.png`, `phase7-phone-after-install.png`, `phase7-live-search.png`, `phase7-tv-zombie-playback.png`, `phase7-tv-after-restart.png`, `phase7-tv-after-restart2.png`, `phase7-phone-recovered.png`, `phase7-final-phone.png`, `phase7-final-tv-replay.png`, `phase7-controls-before.png`, `phase7-remote-paused.png`, `phase7-remote-seek.png`, and `phase7-remote-resumed.png`. No database schema, pairing protocol, IFrame HTML, API-key file, or build script was modified.

## Remaining limits and next check

Automatic filtering can still include a mislabeled non-karaoke upload or reject a genuine one. `videos.list` availability can change between search and playback. Failed playback is visible in session memory, but its reason is not persisted across phone process death. The 45-second watchdog is compiled but has not been exercised on a real stalled video. Audio output remains intermittently unreliable in the emulator and physical TV compatibility is unverified. A full post-change three-song audible run, remote-control sweep, and error 101/150 live test remain open. Repeat those checks on the physical TV before treating playback reliability as complete.
