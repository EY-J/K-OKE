# Phase 1 — Karaoke catalog foundation

**Later Phase 2 update:** The version 1, empty-catalog statements below describe the original Phase 1 milestone. The current phone database version is 4. The owner approved Totoy Bibo as permanent song `0001`. Global's original approved ID later returned IFrame error `150` and remains unavailable; the owner subsequently approved Harana's exact ID for the same song after audible and visual review. The v4 public phone songbook finds and queues it, and the TV emulator displays its timed-lyric video. See [the Phase 2 pilot report](34-FIRST-KARAOKE-SONG-REVIEW.md) for migrations 2–4, device evidence, and remaining checks.

**Status (2026-11-18): implemented in the phone code; live content and device playback remain unverified.** [ADR-011](adr/ADR-011-karaoke-only-catalog.md) is the controlling policy. [ADR-009](adr/ADR-009-phone-library-tv-playback.md) still assigns catalog/queue authority to the phone and playback/display to the TV, but its phone-owned song-file public route is superseded. No real video has been inserted or approved.

## Implemented boundary

The phone opens `koke_catalog.db` with SQLite schema version 1 and foreign keys enabled. It creates `song`, `category`, `song_category`, `discovery_candidate`, `verification_event`, and `karaoke_video`. The eleven category *labels* are seeded; these are not songs or video recommendations. Song numbers are positive and unique, cannot be updated, and cannot be reused because song rows may only be retired, never deleted. Category links use foreign keys. Review events cannot be changed or deleted. An approved video row requires a matching approval event; approval requires an explicit reviewer, notes, and recorded checks of karaoke content, actual picture, actual sound, and embedding. Rejection and revocation remain recorded.

`DiscoveryCandidate` and review methods stay behind the repository's private editorial surface. Public widgets receive only `ApprovedCatalogAccess`, which exposes eligible approved entries and never returns candidate metadata. A public entry must be approved, available, associated with an active categorized song, have original YouTube title/channel metadata, and have metadata checked within 30 days. Startup clears stale candidate API metadata and makes stale approved entries unavailable. On a database-open failure, the public catalog fails closed while pairing and the generated test tone can still run.

YouTube search remains a discovery request, with a karaoke-related term appended when absent. Its raw hits are intersected with eligible approved video IDs before display. The phone queue accepts only entries rechecked against the catalog; Play Now and queued Play recheck before calling the existing acknowledged `youtube.load`. Revocation or metadata expiry removes entries on the next queue refresh. The YT-01 arbitrary URL/ID control is compiled only in debug mode. The official TV IFrame player, pairing, WebSocket protocol, and Media3 tone path were not changed. The queue remains in phone session memory.

This is a **closed empty catalog** at first launch: no content was auto-approved from a title, description, channel, or API flag. The current UI has no reviewer workflow and no metadata refresh job. Those are separate milestones. The existing diagnostic tone and Commons controls are feasibility tools, not approved public songbook entries. TV-side allowlisting is deferred as approved in the task scope; the phone is the initial policy authority.

## Migration and validation

Migration 1 runs on a new phone database. It has no prior production catalog data to import. A database reopened at version 1 retains its schema and records. `sqflite_common_ffi` tests exercise the actual SQLite DDL, foreign keys, constraints, atomic rollback, approval/rejection/revocation, stale metadata, and reopen behavior. Any later schema change must increment `catalogSchemaVersion` and add a forward migration without resetting song numbers or review history.

The public data boundary is enforced in the phone repository and controller. A rooted device or a separately modified authenticated client is outside this first policy gate; the TV does not yet independently allowlist video IDs. SQLite stores YouTube references and metadata, never video bytes. Original YouTube title and channel are displayed separately from the editorial song title/artist. Stored API metadata must be refreshed or removed within its policy window; this implementation currently expires it, so an approved video becomes unavailable after 30 days until a future reviewed refresh mechanism is built.

## Tests and build results

| Check | Result | Limit |
| --- | --- | --- |
| Flutter package resolution | PASS | `flutter pub get` resolved `sqflite` and test-only `sqflite_common_ffi`. |
| Flutter analysis | PASS | `flutter analyze`: no issues. |
| Focused catalog, queue and widget tests | PASS | 14 tests passed using fixture IDs only; no real content was approved. |
| Full Flutter tests | PASS | `flutter test`: 27 tests passed. |
| Mobile debug APK build | PASS | `flutter build apk --debug` built `app-debug.apk` without an API key; no installation or live search claimed. |
| TV debug APK build | PASS | Unchanged `gradlew.bat assembleDebug --console=plain`; 36 tasks were up to date. |
| Live approved karaoke result and TV playback | NOT TESTED | Catalog is deliberately empty; restricted API configuration and human review are separate gates. |
| Physical TV and phone | NOT TESTED | No device claim from these unit tests. |

## Files

Created: `mobile_app/lib/catalog/catalog_models.dart`, `catalog_database.dart`, `migration_001.dart`, `catalog_repository.dart`; `mobile_app/test/catalog/catalog_repository_test.dart`; [ADR-011](adr/ADR-011-karaoke-only-catalog.md); this report.

Modified: `mobile_app/pubspec.yaml`, `pubspec.lock`, `lib/main.dart`, `lib/songbook/songbook_controller.dart`, `songbook_section.dart`, `session_queue.dart`, `test/songbook_queue_test.dart`, `songbook_section_test.dart`; `README.md`, `PROJECT_STATUS.md`, `CHANGELOG.md`, `docs/02-SYSTEM-ARCHITECTURE.md`, `docs/05-API-AND-COMMUNICATION.md`, `docs/06-STORAGE-AND-MEDIA-MANAGEMENT.md`, `docs/08-SONG-CATALOG-AND-CONTENT-RIGHTS.md`, `docs/13-ROADMAP-AND-MILESTONES.md`, `docs/32-YOUTUBE-SONGBOOK-IMPLEMENTATION.md`, `docs/adr/ADR-009-phone-library-tv-playback.md`, and `docs/adr/README.md`. No TV application or WebSocket source file changed.

## Exact next milestone

Build a **private review and metadata-refresh workflow** for one real, individually checked karaoke video: capture the original YouTube ID/title/channel, a stable editorial song number, reviewer/evidence/date, actual TV picture and sound, and embedding availability; then verify that only its approved entry appears in phone search, queue and TV playback. Keep every other candidate private. Live discovery requires a locally configured, working, restricted YouTube Data API key; never put it in source or logs.

Relevant provider references: [YouTube Data API search](https://developers.google.com/youtube/data/reference/rest/v3/search/list), [video metadata](https://developers.google.com/youtube/data/reference/rest/v3/videos), and [YouTube API developer policies](https://developers.google.com/youtube/terms/developer-policies).
