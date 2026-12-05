# Phase 10.5 — Smart Song Discovery

## Requirements and data boundary

Home will show a compact category carousel below the existing four shortcuts. Its songs come only from the imported offline Platinum Volume 59 metadata catalog, never from fabricated records or automatically approved YouTube results. Selecting a song opens the existing karaoke-focused search; queueing remains a separate authenticated V2 action.

The current catalog stores only OPM and International as usable broad recommendation classifications. Other requested categories have no reviewed classification evidence. They must be visible with an honest empty state until a human-reviewed mapping is added. Local usage counts may rank eligible entries on this device; they must not be described as global trends.

## Implementation

Nine requested categories are represented in the carousel. The OPM and International pages show three and four manually selected source-index entries respectively, identified by stable catalog IDs and checked against their stored broad category before display. Picks include Totoy Bibo, Ang Huling El Bimbo, Bahay Kubo (Hale), Zombie, My Way, I Will Survive and Bohemian Rhapsody. These are **catalog metadata picks, not pre-verified YouTube videos**. A tap passes the real title and artist to the existing karaoke-focused search; no queue command is sent until a user chooses a resulting video.

The other seven pages remain explicitly empty because the PDF has no reviewed love, duet, era, genre, seasonal, worship or family classifications. The app does not infer these labels from a title or artist. An editorial review and full-category mapping are needed before populating them. OPM and International offer **Explore category**, which opens the existing Songbook browser at the corresponding full category. The normal Songbook shortcut still opens at All.

The carousel rotates every nine seconds, supports horizontal swipes and pagination indicators, and pauses for 20 seconds after manual page selection. It also pauses while search is open, during suggestion selection, and while the app is backgrounded. Opening search uses the existing floating overlay. The local metadata database now records anonymous selection and accepted queue-add counts for suggestion-origin songs. Those counters affect only ordering within the reviewed pick list; they are not global popularity or trending claims. No participant ID, account, video, audio or lyrics is stored in the usage table.

## Files changed

- `mobile_app/lib/main.dart` — carousel placement, rotation/lifecycle, song selection, search handoff and accepted queue-add counter wiring.
- `mobile_app/lib/songbook/song_discovery.dart` — reviewed source-ID pick lists, category definitions, deterministic local ranking and usage access.
- `mobile_app/lib/songbook/songbook_modal.dart`, `songbook_section.dart` — optional initial category for Explore; regular Songbook still defaults to All.
- `mobile_app/lib/catalog/migration_012.dart`, `migration_001.dart`, `catalog_database.dart` — schema 12 anonymous local usage table and migration.
- `mobile_app/test/discovery_home_test.dart`, `test/songbook/song_discovery_test.dart` — carousel, search, queue, category integrity and persistence tests.
- `mobile_app/test/catalog/catalog_migration_002_test.dart`, `catalog_repository_test.dart`, `test/songbook/songbook_phase9_test.dart` — expected schema version 12.
- `docs/04-DATABASE-DESIGN.md`, this report, `PROJECT_STATUS.md`, `CHANGELOG.md` — documentation.

## Verification and limits

Focused discovery tests cover automatic rotation, swipe and pause, suggestion search without automatic queueing, accepted queue-add tracking, real catalog rows, category restrictions, alternate artists and database reopen.

| Check | Result |
| --- | --- |
| Focused discovery tests | PASS, 4 tests |
| Full Flutter suite (`flutter test --no-pub`) | PASS, 80 tests |
| Flutter analysis (`flutter analyze --no-pub`) | PASS, no issues |
| Key-safe mobile debug build (`tools/build-mobile-with-youtube.ps1`) | PASS |

APK: `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`. It was not installed.

This feature has not been installed or visually accepted on a phone. The seven narrower categories need human-reviewed classification before they can show songs or offer a meaningful full-category browse. The existing search service still requires its configured API key and network for live YouTube results. No TV application or V2 protocol code changed.
