# Discover Songs and Songbook UI unification

**UI navigation update (2026-11-25):** The shared `SongbookSongRow` remains. The horizontal chips described below were subsequently replaced with compact carousel dots and a content-sized card; see [the current refinement](90-DISCOVER-CAROUSEL-AND-CONNECTION-REFINEMENT.md).

**Date:** 2026-11-24<br>
**Status:** Implemented and built; live phone review pending.

Discover Songs and the offline Songbook now render entries through the same `SongbookSongRow` widget. The widget owns the original-number badge, title and artist typography, circular cyan search action, padding, and divider. Discover Songs still invokes its existing suggestion-selection handler; the Songbook still returns the selected metadata to its existing search flow. Neither screen directly queues a PDF entry.

The discovery pagination dots were replaced by one horizontally scrollable row of 11 category chips. The cards, their titles and descriptions, nine curated song pools, launch rotation, swipe behavior and search action remain. “Classics” and “80s/90s” point to the existing **80s & 90s Classics** pool; “Pop” and “Rock” point to the existing **Pop & Rock** pool. These labels do not create new classifications or change any song record. The selected chip is preserved when two labels share a pool.

## Changed files

- `mobile_app/lib/songbook/songbook_song_row.dart` — shared row extracted from Songbook.
- `mobile_app/lib/songbook/songbook_section.dart` — uses the shared row.
- `mobile_app/lib/main.dart` — uses the shared row in Discover Songs and replaces dots with category chips.
- `mobile_app/test/discovery_home_test.dart` — chip navigation, row reuse, search and phone-width checks.
- `mobile_app/test/songbook/songbook_section_test.dart` — shared row assertion and existing Songbook checks.
- This report, `PROJECT_STATUS.md`, and `CHANGELOG.md` — implementation record.

## Verification

Eight focused Flutter widget tests passed across the Discover Songs and Songbook files. They include 320, 360, 393 and 430 px widths, horizontal chip scrolling, shared-row use, the existing search path, and the Songbook’s narrow-screen long-title layout. `flutter analyze` found no issues. The key-safe mobile debug build passed: `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`. No APK was installed; live visual acceptance remains pending. TV source, V2 protocol and queue behavior were not modified.
