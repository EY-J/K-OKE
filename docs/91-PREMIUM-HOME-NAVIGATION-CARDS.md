# Premium Home navigation cards

**Date:** 2026-11-25<br>
**Status:** Implemented and built; live visual review pending.

The four mobile Home shortcuts still occupy a two-column, two-row grid and open the same Songbook, Remote, Queue and Connection screens. Their shared `homeAction` widget now places a 23 px gold icon in a 36 px container to the left of the title and subtitle. Every card has the same 88 px height, navy background, blue-gray border and 15 px corner radius. The formerly permanent cyan Remote highlight is gone. Cyan appears only through the pressed/focused overlay. The title is now “Remote” in normal title case.

At 320 px, longer labels can scale down and subtitles can wrap to two lines within the fixed card; at wider widths the horizontal layout has more room. No navigation, pairing, queue, search, TV or protocol logic changed.

## Changed files

- `mobile_app/lib/main.dart` — one shared card layout and icon choices.
- `mobile_app/test/widget_test.dart` — card dimensions, alignment, icon styling and existing navigation checks.
- `mobile_app/test/discovery_home_test.dart` — responsive grid assertions use card bounds.
- This report, `PROJECT_STATUS.md` and `CHANGELOG.md` — implementation record.

## Verification

Twelve focused widget tests passed across the Home and Discover test files, including 320, 360, 393 and 430 px widths. `flutter analyze` found no issues. The key-safe mobile debug APK build passed at `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`. The APK was not installed; live visual review remains pending.
