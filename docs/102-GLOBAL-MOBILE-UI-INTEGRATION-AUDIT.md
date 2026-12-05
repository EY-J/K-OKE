# Global mobile UI integration audit

Date: 2026-11-26

## Scope and findings

This audit covered the mobile Home, Discover, Songbook, Queue, Remote, Connection, floating Search, notices, theme, and shared motion components. The centralized KokeColors theme contains the approved Soft Midnight Navy and Strong Blue palettes. No old gold UI color tokens remain in mobile_app/lib; the official K-OKE logo artwork was not changed. The existing SQLite theme preference, shared modal transitions, reduced-motion behavior, queue row animations by occurrence ID, and lazy Songbook and Queue lists were retained.

The concrete performance issue found was a Discover carousel timer that continued to advance while a full-screen Home modal or floating Search covered Home. This caused unnecessary hidden widget updates. Home now cancels that timer while Songbook, Remote, Queue, Connection, or Search is open and restarts it when Home is visible. Automatic five-second rotation, manual swiping, foreground pause, and reduced-motion behavior remain covered by tests.

No backend, V2 protocol, security, TV, search service, or queue mutation code changed.

## Verification

- Focused post-change Flutter widget batch: 83 tests passed. A second post-change Songbook batch passed 9 tests, for 92 affected tests total. This includes new timer pause/resume tests for Queue and floating Search, plus theme, motion, Home, Songbook modal, Search, Remote/Queue, and Connection tests.
- An earlier wider audit batch passed 90 tests before the timer fix. Long-list tests reported 11 initially built Songbook rows for a 50-row page and 9 initially built Queue rows for a 100-entry queue.
- Existing widget tests cover target phone widths across affected screens, larger text, modal dismissal, carousel slide/rotation, reduced motion, queue ordering, and theme persistence. This is automated layout coverage, not a claim that every width was visually reviewed.
- Flutter analyze: no issues.
- Key-safe mobile debug build: passed using tools/build-mobile-with-youtube.ps1. The API key was not printed.
- APK: mobile_app/build/app/outputs/flutter-apk/app-debug.apk.
- ADB: emulator-5556 confirmed as the phone; emulator-5554 confirmed as the TV. The phone APK installed with adb install -r and relaunched; com.koke.mobile had process ID 9667. The Connection modal showed Connected afterward. The TV APK and data were untouched.
- Visual emulator review: Dark Home, Light Home, Light Queue, Light Connection, Light Songbook, Light Remote, and Light floating Search. The Queue Clear all action is at the right content edge. Screenshots: Dark Home (historical screenshot excluded from public repository), Light Home (historical screenshot excluded from public repository), Light Queue (historical screenshot excluded from public repository), Light Connection (historical screenshot excluded from public repository), [Light Songbook](screenshots/global-ui-light-songbook.png), Light Remote (historical screenshot excluded from public repository), Light Search (historical screenshot excluded from public repository).

## Limitations

No physical phone review or measured frame-time/FPS benchmark was performed, so 60 FPS is a target, not a verified result. The seven captured states were inspected at one emulator size. Other target widths, text scaling, and detailed motion behavior were exercised by widget tests rather than separate visual emulator sessions. Live YouTube playback, queue command execution, and a second-phone synchronization session were outside this UI-only audit.

## Changed files

- mobile_app/lib/main.dart
- mobile_app/test/discovery_home_test.dart
- docs/102-GLOBAL-MOBILE-UI-INTEGRATION-AUDIT.md
- docs/screenshots/global-ui-dark-home.png
- docs/screenshots/global-ui-light-home.png
- docs/screenshots/global-ui-light-queue.png
- docs/screenshots/global-ui-light-connection.png
- docs/screenshots/global-ui-light-songbook.png
- docs/screenshots/global-ui-light-remote.png
- docs/screenshots/global-ui-light-search.png
- PROJECT_STATUS.md
- CHANGELOG.md
