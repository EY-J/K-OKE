# Floating karaoke search on Home

**Date:** 2026-11-24<br>
**Status:** Implemented and built; live phone acceptance pending.

## Implementation

Home now shows one compact search bar below the K-OKE header. Its trailing search icon opens the search overlay; tapping the rest of the bar opens a focused overlay with the keyboard, an elevated search field, a dimmed and blurred Home background, and a close button. The overlay keeps the query, loading and error states, real karaoke results, and the existing Add to queue action while search is active. The field's search icon and keyboard Search action call the same `searchKaraoke` handler. A second submission of the same query while it is in flight is ignored; the existing generation check discards older responses.

Closing search with X or Android Back clears the query, results, loading and error state and restores the Home placeholder. It also invalidates any in-flight response so reopening begins with an empty search session.

The Songbook's per-song search opens this same overlay. Home's old search heading, separate search button, and explanation are removed. The YouTube search service and filtering, V2 session and queue authorization, Songbook catalog, and TV code were not changed.

## Changed files

- `mobile_app/lib/main.dart` — Home search bar, floating overlay, results presentation, focus and Back handling, and injectable existing search/session dependencies for widget tests.
- `mobile_app/test/floating_search_test.dart` — overlay, search submission, duplicate request, queue action, disconnected state, and dismissal tests.
- `mobile_app/test/widget_test.dart` — updated Home expectations and search action check.
- `mobile_app/test/songbook/songbook_modal_test.dart` — verifies Songbook selection opens the new search overlay.
- `docs/81-FLOATING-KARAOKE-SEARCH.md`, `PROJECT_STATUS.md`, `CHANGELOG.md` — implementation record.

## Verification

| Check | Result |
| --- | --- |
| Focused Home and floating search widget tests | PASS, 7 tests |
| Songbook modal tests | PASS, 2 tests |
| Full Flutter suite (`flutter test --no-pub`) | PASS, 76 tests |
| Flutter analysis (`flutter analyze --no-pub`) | PASS, no issues |
| Key-safe mobile debug build (`tools/build-mobile-with-youtube.ps1`) | PASS |

APK: `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`. It was not installed. The overlay's blur, dimming, focus, search and queue wiring were verified in widget tests. Live keyboard appearance, device layout and API response behavior still need acceptance on an installed phone APK with a connected TV.

## Dismissal reset follow-up (2026-11-24)

The Home search bar now returns to its empty placeholder after X or Back. Search results remain available until dismissal. Dismissal clears the controller, query request state, result/error/loading state, and invalidates in-flight responses. Reopening starts empty. Six focused search widget tests passed, `flutter analyze` found no issues, and the key-safe mobile debug APK build passed. The new APK was not installed for live phone acceptance.
