# Phase 9 — Offline digital songbook implementation

## Songbook modal refinement (2026-11-23)

The main phone screen now has one `Songbook` button instead of an always-expanded 50-row section. `SongbookModal` presents the existing `SongbookSection` inside a full-screen, scrollable dialog with a labeled X control; system Back closes it too. Selecting a numbered row returns its metadata, closes the modal and invokes the same karaoke-focused YouTube search. Direct search and the TV-owned V2 queue remain on the main screen. A phone-width (390 × 844) widget test caught a 20 px pagination-row overflow; the page label is now constrained and ellipsized. No catalog, TV, WebSocket, approval or playback logic changed.

Changed files for this UI refinement: `mobile_app/lib/main.dart`, new `mobile_app/lib/songbook/songbook_modal.dart`, `mobile_app/lib/songbook/songbook_section.dart`, new `mobile_app/test/songbook/songbook_modal_test.dart`, `mobile_app/test/widget_test.dart`, `README.md`, `PROJECT_STATUS.md`, `CHANGELOG.md`, and this report. Focused Songbook/main widget tests passed; the final full Flutter suite passed 59 tests; `flutter analyze` found no issues. `tools/build-mobile-with-youtube.ps1` produced `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` (SHA-256 `0A4073C60FB6865F292757DA62B091323B8C4F64E8EDC852123417E033DC7950`). The APK was not installed; on-device layout, focus, and songbook-to-live-YouTube behavior remain unverified for this build.

**Status (2026-11-23): Source implementation and automated validation passed; emulator and physical-device acceptance not run.** The owner prohibited APK installation without separate authorization. Phase 8J.15's two-phone live activation acceptance is also still open.

## Implemented behavior

- Extracted all 78 pages of the owner-supplied Platinum Karaoke P-Series Volume 59 PDF into a versioned, metadata-only Flutter asset. The source PDF, lyrics, audio and YouTube streams are not embedded. [Extraction audit](72-PLATINUM-VOL59-EXTRACTION.md) records source hash, counts, visual checks and regeneration commands.
- Added phone SQLite schema 10 with a separate `songbook_entry` source index and `songbook_import` version marker. The 7,646 rows import transactionally. Original karaoke numbers remain TEXT, so leading zeros and printed number collisions survive. Existing historical `song`, approvals, and V2 session storage are not changed.
- Public repository exposes only 370 conservatively classified OPM and 1,182 International rows. Explicit Visayan/Bisrock (124) and Ilocano (37) labels are excluded; 5,933 uncertain rows are private `needs_review`. [Classification report](73-SONGBOOK-CLASSIFICATION.md) explains the evidence limits and editorial follow-up.
- Added the phone `SONGBOOK` section with category chips, A–Z selection, local title/artist/original-number search, and 50-row pages. Selecting a row sets the existing karaoke YouTube search query (with a known “Eraser Heads” search spelling alias), displays filtered video candidates, and leaves the Add to queue choice to the user. The printed number is never sent as a video ID. Direct YouTube search remains available.
- TV source, pinned WSS, owner activation, V2 queue/revision logic, and official IFrame player were not modified. [ADR-026](adr/ADR-026-offline-songbook-metadata.md) records the separate source-index decision.

## Files changed

| Area | Files |
| --- | --- |
| Extraction | `tools/songbook/README.md`, `extract-pdf.mjs`, `build-catalog.mjs`, `verify-catalog.mjs`; `mobile_app/assets/songbook/platinum-p59-v1.json` |
| SQLite | `mobile_app/lib/catalog/migration_001.dart`, `migration_010.dart`, `catalog_database.dart` |
| Phone | `mobile_app/lib/songbook/songbook_repository.dart`, `songbook_section.dart`, `mobile_app/lib/main.dart`, `mobile_app/pubspec.yaml` |
| Tests | `mobile_app/test/songbook/songbook_phase9_test.dart`, `songbook_section_test.dart`, `mobile_app/test/widget_test.dart`, `mobile_app/test/catalog/catalog_migration_002_test.dart`, `catalog_repository_test.dart` |
| Docs | `docs/adr/ADR-026-offline-songbook-metadata.md`, `docs/adr/README.md`, `docs/04-DATABASE-DESIGN.md`, `docs/72-PLATINUM-VOL59-EXTRACTION.md`, `docs/73-SONGBOOK-CLASSIFICATION.md`, this report, `README.md`, `PROJECT_STATUS.md`, `CHANGELOG.md` |

## Validation actually executed

| Check | Result |
| --- | --- |
| Node catalog verifier | PASS: 78 pages, 7,646 rows, unique internal IDs, source-number collisions, public exclusion rules and counts |
| Committed extractor reproducibility | PASS: regenerated JSON from supplied PDF matched packaged asset byte for byte |
| Flutter catalog/UI/migration focused tests | PASS: 5 tests |
| Full Flutter tests, final asset/source | PASS: 55 tests |
| `flutter analyze`, final source | PASS: no issues |
| TV `:app:testDebugUnitTest --offline` | PASS: Gradle task succeeded; 64 existing JVM test cases in result XML, test task up-to-date |
| Key-safe mobile debug build, final asset/source | PASS: `tools/build-mobile-with-youtube.ps1` |
| Key-safe TV debug build | PASS: `tools/build-tv-with-youtube.ps1`; TV source unchanged and artifact reused |
| Built mobile APK content check | PASS: contains `assets/songbook/platinum-p59-v1.json`; no PDF, MP3 or OGG entry found |
| APK installation / two-phone queue acceptance / audible playback | NOT TESTED this phase; no APK installed |

Build artifacts:

- Phone: `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`, SHA-256 `CED8980A2C0AF9D9B42070C57E171B3D370D1129AEF92714F5BE1493129079AA`.
- TV: `tv_app/app/build/outputs/apk/debug/app-debug.apk`, SHA-256 `23B5D1B7AB8AD9FE93B438BBF47623047636C898A049FE8E644A25F172C19EA8`.

No key or signing credential is recorded here. Both builds used the existing ignored local key-safe configuration. The TV build is a regression artifact; no TV source changed.

## Limitations and live acceptance

The source PDF is a printed index, not evidence that a YouTube karaoke video exists or is embeddable. The category rules deliberately hold most rows for human review. An initial public OPM/International classification is based on conservative performer and title-language cues rather than individual song-language verification; ambiguous material should be checked editorially before a wide release. SQLite browse works offline, but YouTube discovery and TV playback require the configured API, network, a connected/activated V2 session and a permitted karaoke result. Real two-phone queue synchronization, live songbook-to-TV playback and physical Android TV performance were not re-tested because new APK installation was prohibited.

For authorized live validation: install the two APKs without clearing data, open the Songbook on both phones, search `3057` under OPM, select “Ang Huling El Bimbo,” choose a valid karaoke candidate, and add it to the TV queue. Repeat with International `0079` for “Zombie.” Verify both phones show the same TV-owned queue revision and that actual picture/sound are observed. Test offline category/number browse with network disabled, then restore network before searching YouTube. Do not infer audible playback from a PLAYING status alone.
