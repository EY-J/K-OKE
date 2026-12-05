# Home search and Connection modal

**Status (2026-11-24): Implemented and built; live phone acceptance pending.**

The Flutter Home screen now places the existing karaoke search field and results directly below K-OKE branding. The search submit and Add to queue actions still call the original search and TV-authoritative V2 command handlers. A Songbook selection returns to this top search section and starts the same karaoke-focused search.

Home's four shortcuts are Songbook, Remote, Queue and Connection. The separate Search tile and large permanent CONNECT TO TV card were removed. Connection opens a full-screen modal with the existing session status, connected-phone count, TV identifier, error message, QR scan, debug-only emulator QR paste, reconnect, leave/unpair and pairing guidance. The modal listens to the same `SharedSessionConnection` instance as Home; close and system Back dismiss it without disconnecting. The QR/PIN, WSS and TV authority logic was not changed.

## Files changed

- `mobile_app/lib/main.dart` — Home layout, search placement, Connection shortcut/modal wiring and Songbook-to-search scroll.
- `mobile_app/lib/connection_modal.dart` — presentation of the existing V2 join controls.
- `mobile_app/test/widget_test.dart` — top search, shortcut visibility, modal open/close/Back and emulator paste flow.
- `mobile_app/test/connection_modal_test.dart` — action callbacks, joined/reconnecting state and 320 px scrolling layout.
- `PROJECT_STATUS.md`, `CHANGELOG.md`, and this report.

## Verification

| Check | Result |
| --- | --- |
| Focused Home and Connection widget tests | PASS: 6 tests |
| Full Flutter suite | PASS: 72 tests |
| `flutter analyze --no-pub` | PASS: no issues |
| Key-safe mobile debug build | PASS: `tools/build-mobile-with-youtube.ps1` |
| Live phone UI and QR pairing with this APK | NOT TESTED: APK not installed |

APK: `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` (207,536,617 bytes; SHA-256 `F95227E3DE7FA210BDD43AB87AE065A52F6913F786FE6EFB4821379CB0F15AEC`). The local YouTube API key was supplied through the existing ignored configuration and was not printed. TV source and APK were unchanged. No application data was cleared.
