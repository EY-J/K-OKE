# Discover carousel and Connection modal refinement

**Later Discover update (2026-11-25):** The immediate card replacement and nine-dot row described below were superseded by a horizontal slide transition and a compact five-indicator window. Automatic rotation was removed. The Connection modal change remains current; see [the Discover update](92-DISCOVER-SLIDING-CAROUSEL-AND-FIVE-PICKS.md).

**Date:** 2026-11-25<br>
**Status:** Implemented and built; live visual review pending.

Discover Songs again shows one category at a time with swipe navigation and centered pagination dots. The active dot is an elongated cyan pill; inactive dots are muted circles. The card now sizes to its actual heading, description and `SongbookSongRow` children, so a short list does not leave a fixed-height blank area. The existing nine curated categories, launch rotation, suggestion selection and karaoke search action remain unchanged. This supersedes the chip navigation introduced in [the earlier UI report](89-DISCOVER-SONGBOOK-UI-UNIFICATION.md); the shared Songbook row remains in use.

The Connection modal no longer renders a manual **Reconnect TV** button. With a saved pairing while disconnected, it centers the compact Scan TV QR button and places Leave and unpair below. Without a pairing it shows only the centered Scan action. Connected actions remain side by side. The existing generic error appears only when `session.error` is present. The debug-only emulator paste action, automatic retry in the session manager, QR join, unpair and V2 security code were not changed.

## Changed files

- `mobile_app/lib/main.dart` — content-sized Discover card, swipe navigation and pagination dots.
- `mobile_app/lib/connection_modal.dart` — removes the manual Reconnect button and adjusts disconnected actions.
- `mobile_app/test/discovery_home_test.dart` — carousel, dots, content sizing, shared row and narrow layout checks.
- `mobile_app/test/connection_modal_test.dart` — disconnected, connected, error and action checks.
- This report, `docs/89-DISCOVER-SONGBOOK-UI-UNIFICATION.md`, `PROJECT_STATUS.md`, and `CHANGELOG.md` — documentation.

## Verification

Fifteen focused Flutter widget tests passed across the Discover, Connection and Songbook row files, including a four-row narrow-screen clipping check. `flutter analyze` found no issues. The key-safe mobile debug build passed and produced `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`. The APK was not installed. Live appearance and device interaction remain unverified; no TV code was changed.
