# Discover Songs automatic carousel rotation

**Date:** 2026-11-25<br>
**Status:** Implemented and built; live visual review pending.

The Discover Songs carousel advances to the next existing category every five seconds and wraps from the last category to the first. It reuses the horizontal `AnimatedSwitcher` slide and compact, centered five-indicator window described in [the previous carousel report](92-DISCOVER-SLIDING-CAROUSEL-AND-FIVE-PICKS.md). It changes only category browsing; no song is played or queued automatically.

A single cancellable timer runs while the Home widget is foregrounded. A swipe cancels it at drag start, changes the category when the drag ends, then starts a fresh five-second interval. A pagination tap also restarts the interval. Backgrounding and widget disposal cancel the timer; foreground resume starts a new interval. When the platform requests reduced motion, automatic rotation is disabled and manual category navigation remains available. The carousel's size transition is effectively immediate in this mode to avoid a Flutter zero-duration layout assertion.

The former automatic nine-second rotation had been removed by the sliding-carousel change. This restores rotation at the newly requested five-second interval without changing the category pools, five suggestions per category, shared Songbook rows, search flow, queue, connection, or TV app.

## Verification

- `flutter test test/discovery_home_test.dart --reporter expanded`: **14 passed**. Focused tests cover the five-second interval, horizontal slide, last-to-first loop, both swipe directions, swipe hold and timer reset, dot synchronization and timer reset, lifecycle pause/resume, timer disposal, reduced motion, song search and queue isolation.
- `flutter analyze`: **passed, no issues**. A pre-existing missing-braces lint in `songbook_repository.dart` was corrected without changing behavior.
- `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-mobile-with-youtube.ps1`: **passed**. APK: `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`. The script suppresses credential-bearing build output.

The APK was not installed. Visual behavior on an Android device or emulator remains unverified.

## Changed files

- `mobile_app/lib/main.dart` — timer, lifecycle and gesture handling, reduced-motion size transition.
- `mobile_app/test/discovery_home_test.dart` — focused carousel regression tests.
- `mobile_app/lib/songbook/songbook_repository.dart` — braces only, to clear a pre-existing analysis lint.
- This report, `PROJECT_STATUS.md`, and `CHANGELOG.md` — documentation.
