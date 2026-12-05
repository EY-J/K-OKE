# Direct YouTube karaoke search

**Status:** Implemented and locally validated (2026-11-19). Live Data API search, automatically filtered result playback, and physical TV behavior remain **NOT VERIFIED** because this APK has no configured YouTube API key and the physical TV is unavailable. The owner confirmed sound from approved song `0001` during this work, before the last metadata/query-guard rebuild. [ADR-012](adr/ADR-012-direct-filtered-youtube-search.md) defines the public search boundary.

The phone presents one live karaoke search, result thumbnails and channel attribution, queue, and Play Now. Input is expanded to karaoke-specific queries without requiring the user to type “karaoke.” A strict title/query match and negative screening precede current `videos.list` status checks. Automatically filtered results remain distinct from human-approved SQLite entries and are never labeled verified. Queue and Play Now recheck eligibility. The approved song `0001`, migrations, and review history remain untouched. The official TV player, pairing, and WebSocket stay unchanged.

## Implementation

- The connected phone opens with a prominent **K-OKE KARAOKE SEARCH** field. The unpaired state keeps QR controls visible first. Public category chips, approved suggestions, and the old “More Songs” placeholders are removed from the phone UI. The session queue and paired remote remain.
- `karaokeDiscoveryQueries` supplies up to four ordered variants. The live service normally spends one or two `search.list` requests; it tries the minus-one and sing-along fallbacks only if the first two yielded no plausible IDs. It stops at ten unique plausible IDs and makes one batched `videos.list` details request. An input already containing karaoke, videoke, or minus-one is searched once; an input containing only “instrumental,” “sing along,” or “backing track” gains “karaoke” without duplicating those terms. The existing API wrapper supplies `type=video`, `videoEmbeddable=true`, Android package/certificate headers, and a key from the existing build configuration. [Google documents a cost of 100 quota units for `search.list`](https://developers.google.com/youtube/data/reference/rest/v3/search/list) and [1 unit for `videos.list`](https://developers.google.com/youtube/data/reference/rest/v3/videos/list).
- An automatic result requires all meaningful query words in the video title, an explicit title indicator (`karaoke`, `videoke`, or `minus one`), no obvious official video/audio, live, reaction, tutorial, compilation, or vocal-cover label, and no contradictory description phrase. “Instrumental” or a karaoke channel name alone cannot qualify a result. `videos.list` must report public and embeddable; Philippines region blocking is rejected when supplied. Missing/deleted IDs are absent from the details response and therefore omitted. These rules are deliberately conservative, but metadata **cannot prove** the actual audio or lyrics.
- Live results remain in phone session memory, carry their original YouTube title/channel/thumbnail and the search query, and display **Automatically filtered — not personally verified**. Manually approved SQLite songs show **Human-approved karaoke** and keep their editorial title and permanent number. Duplicate IDs are collapsed in favor of the approved record. Known rejected, revoked, or unavailable uploads are excluded from automatic results. No automatic result enters the approved catalog or private review tables.
- Queue insertion and Play Now revalidate the exact current-search live object against current API details. A queued live result is revalidated before playback. Approved entries continue through the SQLite eligibility check. Both routes use the existing acknowledged `youtube.load` command and official TV IFrame. No raw public video-ID input is connected to the queue; the arbitrary-ID diagnostic remains debug-only.
- Search failures show a useful error without presenting ordinary YouTube videos. If an approved local result exists, it stays visible alongside a live API configuration error. A successful search with no eligible result says **No karaoke versions found for this song.**

## Validation results

| Requirement | Result |
| --- | --- |
| Bed of Roses strict eligibility; Zombie and other ordinary-title expansion | PASS with fixture API responses and unit tests; live Google results NOT TESTED |
| Totoy Bibo ordinary-title search | PASS on final paired phone emulator for human-approved `0001` |
| No manual karaoke keyword; qualified-term suppression | PASS in query and UI tests |
| Official music videos/audio, live, vocal cover, unrelated song, no strong indicator | PASS: conservative fixture filter rejects these titles |
| ID deduplication; Android identity headers; one details batch | PASS with local HTTP fixture server |
| Private, deleted/missing, nonembeddable, PH-blocked video | PASS in details parser fixtures |
| Empty state | PASS in widget test |
| Automatically filtered result queue and Play Now | PASS with injected live-service fixture; actual Google result/TV playback NOT TESTED |
| Arbitrary live object outside active search | PASS: controller rejects queue and Play Now in unit test |
| Existing `0001` approval history; known unavailable upload blocked from live path | PASS: existing database migration/review tests and new exclusion test; no migration changed |
| Final emulator pairing and approved `0001` playback | PASS: TV `emulator-5554`, phone `emulator-5556`; QR helper paired, phone queued `0001`, TV accepted `youtube.load`, visible timed lyric frames captured on the exact final APK |
| Audio in this direct-search work | PASS: owner personally confirmed the approved Harana `0001` backing through PC speakers before the last metadata-guard rebuild; audio on the exact final APK and automatically filtered results was not separately checked |
| Live YouTube Data API search with real key | BLOCKED: no local key file or environment configuration was found; final APK is keyless |
| Physical TV | NOT TESTED |
| Flutter analysis / full test suite / mobile debug APK | PASS: zero analysis issues, 48 tests, build succeeded |
| TV debug APK | NOT REBUILT: no TV source, manifest, or protocol changed; the installed TV app performed the emulator regression |

Screenshots: connected search at the top of the phone UI (historical screenshot excluded from public repository), approved Totoy Bibo result and queue on the final APK (historical screenshot excluded from public repository), and timed lyrics on TV from the final APK (historical screenshot excluded from public repository). The TV screenshot is visual evidence; sound is recorded from the owner's separate listening confirmation earlier in this work.

## Changed files

New: `mobile_app/lib/songbook/live_karaoke_search.dart`, `mobile_app/test/live_karaoke_search_test.dart`, [ADR-012](adr/ADR-012-direct-filtered-youtube-search.md), and this report. Modified: `mobile_app/lib/catalog/karaoke_query_expansion.dart`, `catalog_repository.dart`, `catalog_models.dart` (approval comment), `mobile_app/lib/songbook/songbook_controller.dart`, `songbook_section.dart`, `session_queue.dart`, `mobile_app/lib/main.dart`, `mobile_app/test/catalog/candidate_discovery_test.dart`, `mobile_app/test/songbook_queue_test.dart`, `songbook_section_test.dart`, `widget_test.dart`, `README.md`, `PROJECT_STATUS.md`, `CHANGELOG.md`, `docs/02-SYSTEM-ARCHITECTURE.md`, `docs/08-SONG-CATALOG-AND-CONTENT-RIGHTS.md`, `docs/13-ROADMAP-AND-MILESTONES.md`, `docs/35-SMART-KARAOKE-DISCOVERY.md`, `docs/adr/ADR-011-karaoke-only-catalog.md`, and `docs/adr/README.md`. No TV source, SQLite migration, WebSocket protocol, or API-key source was changed.

## Remaining manual validation

1. Configure the existing Android-app-restricted YouTube Data API key locally using the existing setup in [YT-02](32-YOUTUBE-SONGBOOK-IMPLEMENTATION.md). Keep it out of source, screenshots, logs, and commits. Rebuild/reinstall the phone APK without clearing its data.
2. On paired emulators, search `Bed of Roses`, `Zombie`, `My Way`, `Perfect`, `Totoy Bibo`, and `Bohemian Rhapsody` without adding “karaoke.” Record actual API errors and quota use. Check that every displayed live result has an explicit karaoke title, matches the requested song, and is labeled automatically filtered. An empty result must stay empty.
3. Queue and play one automatically filtered result. Personally inspect the picture, timed lyrics where applicable, and audible backing track; test pause and seek. If content is wrong or YouTube refuses embedding, record the exact video ID and failure. A metadata match is not a human approval.
4. Repeat the pairing and playback run on the physical Xiaomi TV stick before claiming device compatibility. Recheck stored approved-video metadata under [YouTube's API data refresh policy](https://developers.google.com/youtube/terms/developer-policies/).
