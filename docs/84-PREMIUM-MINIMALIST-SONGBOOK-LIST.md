# Phase 10.7 — Premium minimalist Songbook list

## Requirements and boundary

Restyle only the Songbook result rows: a rounded gold-number badge, prominent white title, muted artist, circular cyan search action, and subtle separators. Keep the full-screen modal, category and first-letter filters, local title/artist/number search, source references, pagination, row selection, and existing karaoke search handoff. The source catalog, TV, V2 queue, and playback authority must not change.

Implementation and verification results are recorded below after validation.

## Implementation

`SongbookSection._resultRow` now presents each catalog result as a compact row on the existing midnight-navy surface. A fixed-width, rounded blue-navy badge keeps original four- or five-digit Platinum numbers vertically aligned and displays them in gold. The title is bold white; the artist and any additional consolidated source numbers remain muted and wrap in the flexible middle column. A 48 × 48 logical-pixel circular Material button provides a subtly elevated cyan search icon. A thin, indented divider separates rows without introducing individual cards or heavy borders.

The row and its icon still call the **same existing** `onSelect(entry)` callback. The modal returns the selected `SongbookEntry` to Home, which starts the existing karaoke-focused YouTube search with its title and artist. No result is queued automatically. The number badge scales long printed numbers to fit while retaining their full text and catalog ID.

No data, schema, filter, pagination, Songbook modal navigation, TV application, or V2 protocol code changed. All/OPM/International, title/artist/number search, A–Z dropdown and 50-row pagination retain their existing handlers. Different artists with the same title remain separate source entries.

## Files changed

- `mobile_app/lib/songbook/songbook_section.dart` — result-row layout, colors, circular search action, and separators.
- `mobile_app/test/songbook/songbook_section_test.dart` — small-screen wrapping, badge/button appearance, source-reference and icon-interaction checks; existing combined-filter assertions remain.
- This report, `PROJECT_STATUS.md`, and `CHANGELOG.md` — implementation and validation record.

## Verification

| Check | Result |
| --- | --- |
| Focused Songbook widget tests (`songbook_section_test.dart`, `songbook_modal_test.dart`) | PASS, 4 tests |
| Full Flutter test suite (`flutter test --no-pub`) | PASS, 81 tests |
| Flutter analysis (`flutter analyze --no-pub`) | PASS, no issues |
| Key-safe mobile debug build (`tools/build-mobile-with-youtube.ps1`) | PASS |

The focused tests check a 320-pixel phone width with a long title and artist, no overlap with the 48-pixel action, rounded badge and circular cyan icon styling, icon selection of the correct catalog ID, preserved alternate source number, combined filters, modal scroll through 50 rows, close/Back, and song-to-search handoff. The complete suite also covers existing catalog and V2 phone behavior.

APK: `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` (207,571,720 bytes). It was **not installed**. Visual appearance and touch behavior on a physical phone remain unverified; this task did not change TV playback or shared-session behavior.
