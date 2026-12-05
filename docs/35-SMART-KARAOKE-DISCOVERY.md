# Phase 3 — Smart karaoke discovery

**Status:** Implemented and locally tested on 2026-11-18. [ADR-011](adr/ADR-011-karaoke-only-catalog.md) remains the catalog policy. No TV protocol, YouTube IFrame, API-key mechanism, or SQLite schema changed. Live multi-query discovery is **not verified** because the current debug APK was built without an API key.

**Current architecture note (2026-11-19):** [ADR-012](adr/ADR-012-direct-filtered-youtube-search.md) replaces this phase's approved-only public search, suggestions, and categories with direct filtered YouTube karaoke search. The private human-review workflow and approved SQLite history remain. See [the current report](36-DIRECT-YOUTUBE-KARAOKE-SEARCH.md).

## Required behavior

- Public songbook search reads eligible, human-approved SQLite entries by ordinary title, artist, or permanent number. Empty results say **No verified karaoke version available yet.** Public searches do not spend YouTube Data API quota or expose private candidates.
- A developer-only discovery action expands an ordinary title into karaoke, instrumental karaoke, minus-one, and sing-along query variants. A query already containing a karaoke qualifier is sent once. The explicit action stops when enough unique plausible IDs are collected, deduplicates IDs before one `videos.list` lookup, and never automatically approves a result.
- `search.list` hits are screened for obvious non-karaoke labels before detail lookup. `videos.list` checks public status, embeddability, and Philippines region restrictions where supplied. Those checks are metadata screening, not proof of actual karaoke or continued playback.
- The debug review surface shows title, channel, thumbnail, video ID, and an official TV IFrame preview through the existing paired command. A human reviewer records karaoke content, picture, audio, lyric applicability and review notes. Approval and rejection are explicit actions with reviewer and UTC date in immutable verification events. A new song number is reserved only in the same transaction as a successful approval.
- Public category entry points and future suggestions must query the approved catalog, never the candidate table. Existing permanent song `0001` and its two approval events remain unchanged.

## Validation gate

Unit tests cover query variants and deduplication, screening, private/public separation, review decisions, numbering, ordinary-title public search, and song `0001` migration. Run Flutter analysis and all tests, then mobile and unchanged TV debug builds. Capture the developer workflow on an emulator when available. A keyless build cannot prove live YouTube discovery; no key is printed, extracted, or saved to source.

## Implemented behavior

The public phone songbook now searches **only** the approved SQLite catalog. Typing an ordinary title such as `Totoy Bibo` finds approved song `0001` without the word “karaoke.” Typing `Zombie` currently gives **No verified karaoke version available yet.** The public search does not contact YouTube or show a private candidate. Suggestions are a bounded projection of approved entries; category chips are shown only for categories with an eligible approved video. The existing eleven category labels remain in the schema, including 80s and 90s; labels alone do not create public results.

The debug-only **Developer Candidate Review** action uses the existing `YouTubeSearchApi` and Android identity headers. An ordinary title generates up to four ordered variants: `Karaoke`, `Instrumental Karaoke`, `Minus One`, and `Sing Along`. A query already containing a qualifier is sent once. Results are screened by title for obvious official audio/music videos, live performances, reactions, vocal covers, albums, and tutorials. Potential IDs are deduplicated, capped at ten, and sent in one `videos.list` detail request. Details reject nonpublic, nonembeddable, or Philippines-blocked items when that metadata is supplied. Returned records remain private and pending. A title, channel, description, or API flag **never** approves a recording.

The debug review UI now shows pending title, channel, thumbnail when available, and video ID; it previews the exact ID through the paired official TV IFrame command. A person must record reviewer, reason, karaoke content, picture, audio, embedding, and timed lyrics or an explicit instrumental exception. The approval path requires the selected ID to have been previewed, shows a confirmation dialog, and writes an immutable event with the current UTC time. It can attach the approved video to an existing permanent number or create a new song and approval in one SQLite transaction. Rejection records reviewer, UTC time, and reason without publishing anything. Public browse refreshes after approval. These controls exist only in a debug build and are absent from release.

## Emulator and automated results

| Check | Result |
| --- | --- |
| Query variants, qualified-term suppression, duplicate IDs, one detail lookup, metadata screening | PASS in unit tests with fixture API responses |
| Incomplete review cannot publish; approval/rejection data constraints; new-song number/approval transaction | PASS in tests |
| Fresh and upgraded song `0001` approval history | PASS in migration tests; v4 unchanged |
| Public ordinary-title search | PASS: `Totoy Bibo` returns Harana video as `0001`; `Zombie` shows the verified-empty state |
| Suggestions/categories | PASS: emulator showed only approved `0001` and OPM; fixture tests cover approved-only projections |
| Pairing, queue, TV load after phone update | PASS: camera-free QR helper paired emulators; phone queued `0001`; visible TV emulator loaded `zF0fItihuAo` with actual video frames and reported 249.4-second duration |
| Sound in this Phase 3 TV run | NOT VERIFIED by an independent listening result in this report; Phase 2 owner confirmation remains recorded separately |
| Live multi-query YouTube Data API discovery | NOT TESTED: the current APK has no locally configured API key; no key was extracted or displayed |
| Physical Android TV | NOT TESTED |
| Flutter analysis and tests | PASS: no analysis issues; all 39 tests pass |
| Mobile and TV debug builds | PASS: final mobile APK and unchanged TV Gradle debug APK build |

Screenshots: approved browse with OPM and song 0001 (historical screenshot excluded from public repository), plain Zombie empty result (historical screenshot excluded from public repository), plain Totoy Bibo result (historical screenshot excluded from public repository), queued song 0001 (historical screenshot excluded from public repository), TV player (historical screenshot excluded from public repository), and debug discovery controls (historical screenshot excluded from public repository). The debug screenshot shows the entry point; a real pending-candidate review form and live API response were not captured. No new song or video was approved in Phase 3.

## Changed files

New: `mobile_app/lib/catalog/karaoke_query_expansion.dart`, `mobile_app/test/catalog/candidate_review_section_test.dart`, and this report. Modified phone source: `mobile_app/lib/catalog/candidate_discovery.dart`, `candidate_review_section.dart`, `catalog_repository.dart`, `mobile_app/lib/songbook/songbook_controller.dart`, `songbook_section.dart`, and `mobile_app/lib/main.dart`. Modified tests: `mobile_app/test/catalog/candidate_discovery_test.dart`, `catalog_repository_test.dart`, `mobile_app/test/songbook_queue_test.dart`, and `songbook_section_test.dart`. Documentation updates: `README.md`, `PROJECT_STATUS.md`, `CHANGELOG.md`, and `docs/07-PLAYBACK-AND-LYRICS-ACCURACY.md`. No TV source, schema migration, protocol file, ADR, or API key was changed.

## Manual follow-up

1. For live private discovery, build the debug phone APK with an already configured Android-app-restricted YouTube Data API key via the existing `YOUTUBE_API_KEY` dart-define mechanism. The current installed APK is keyless. On the paired phone, enter `Zombie` in **Developer Candidate Review** and tap **Find Private Candidates**. Confirm each query and one deduplicated `videos.list` batch without logging the key.
2. Inspect each private candidate on the TV through **Preview on TV**. Personally confirm actual backing, picture, timed lyrics where applicable, sound, and current embedding. Record reviewer and reason. Approval needs a deliberate confirmation; do not approve from metadata alone.
3. Repeat on the physical Xiaomi TV stick before making device compatibility claims. Recheck the availability of approved YouTube IDs over time; provider owners can change embedding or access.
