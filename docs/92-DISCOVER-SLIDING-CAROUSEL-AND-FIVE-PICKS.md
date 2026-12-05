# Discover sliding carousel and five suggestions

**Date:** 2026-11-25<br>
**Status:** Implemented and built; live visual review pending.

Discover Songs now slides horizontally between categories when swiped or when a pagination indicator is tapped. The former fixed-height `PageView` had left empty space beneath short lists; the current `AnimatedSwitcher` uses opposing horizontal `SlideTransition`s and `AnimatedSize` so the shared Songbook rows determine card height. A widget test checks card positions halfway through a swipe. Category changes are user-driven; automatic nine-second rotation was removed.

The catalog selector now targets **five** source-index suggestions per existing curated category, prioritizing four popular/curated and one discovery entry where eligible. The existing review mappings, catalog titles, artists, printed numbers, launch history and no-repeat-within-launch rule remain. The focused database test confirms 45 distinct selections across the nine current pools. A pool with seven or eight entries must repeat some songs between consecutive five-song launches; the selector still prefers unseen entries first.

The app currently has **nine** curated pools. The prompt's eleven labels split “Pop & Rock” into Pop/Rock and “80s & 90s Classics” into Classics/80s–90s. This change preserves those combined reviewed pools and does not invent two new classifications. Suggestions are offline source-index metadata, not preselected YouTube videos; tapping one still opens the existing karaoke-filtered search before any queue action.

Pagination is centered beneath the card. At most five indicators are visible: a cyan 18 px active pill and muted 7 px inactive circles with about 6 px of visual separation. The window moves as the user reaches later categories.

## Changed files

- `mobile_app/lib/main.dart` — horizontal slide, content-sized card, compact dot window, no automatic rotation.
- `mobile_app/lib/songbook/song_discovery.dart` — five-entry selection target.
- `mobile_app/test/discovery_home_test.dart` — motion, backward navigation, fifth row search, dots and narrow layout.
- `mobile_app/test/songbook/song_discovery_test.dart` — five-entry catalog and launch history assertions.
- This report, `docs/83-COMPLETE-DISCOVERY-CATEGORIES.md`, `docs/90-DISCOVER-CAROUSEL-AND-CONNECTION-REFINEMENT.md`, `PROJECT_STATUS.md`, and `CHANGELOG.md` — documentation.

## Verification

Ten focused Flutter tests passed across the carousel and discovery repository files. They verify five catalog rows per existing pool, 45 distinct launch selections, a visible slide mid-transition, previous/next navigation, five-dot window, fifth-row search and 320–430 px layouts. `flutter analyze` found no issues. The key-safe mobile debug build passed at `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`. The APK was not installed; live visual review remains pending. No TV, V2, Songbook, Connection or navigation-card source changed.
