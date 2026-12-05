# Global mobile Dark and Light Mode

Date: 2026-11-26

## Implementation

The Flutter app now has centralized `ThemeData`, `ColorScheme`, and `KokeColors` semantic tokens for Dark and Light Mode. Dark retains the existing navy, cyan and gold appearance. Light uses white and soft blue-gray surfaces, navy text, and adjusted cyan, gold and error accents. The compact Home header toggle changes the global theme without recreating the Home screen. The transition lasts 230 ms and is disabled when the platform requests reduced motion.

The selected mode is stored in a separate local SQLite preference database, `koke_theme_preferences.db`, using the existing `sqflite` dependency. The app reads it before the first Flutter frame; absent a preference, Dark Mode is selected. Theme writes are serialized. Existing queue and catalog databases are untouched.

Home, Discover Songs, Songbook and its shared song rows, floating Search, Queue, Remote, Connection and its tutorial, notices, text fields, and dialogs now use the theme tokens. The existing search, queue, V2 authentication, pairing, and TV playback logic were not changed. The Search overlay retains its blur and outer close control; its foreground text field explicitly avoids the global input fill so the rounded floating surface renders correctly in Light Mode.

## Changed files

- `mobile_app/lib/koke_theme.dart` — new palettes, themes, preference persistence.
- `mobile_app/lib/main.dart` — theme ownership, header toggle, Home/Discover/Search colors.
- `mobile_app/lib/koke_motion.dart` — theme-aware floating notice.
- `mobile_app/lib/remote_screens.dart` — Queue and Remote colors.
- `mobile_app/lib/connection_modal.dart` and `connection_tutorial.dart` — Connection modal and illustration card colors.
- `mobile_app/lib/songbook/songbook_modal.dart`, `songbook_section.dart`, and `songbook_song_row.dart` — Songbook colors.
- `mobile_app/test/koke_theme_test.dart` — new focused theme tests.
- `mobile_app/test/widget_test.dart` — current Queue empty-state expectation.
- `PROJECT_STATUS.md`, `CHANGELOG.md`, and this report.
- `docs/screenshots/theme-*.png` — emulator visual evidence.

No TV source or protocol files were changed. No dependency was added.

## Verification

| Check | Result |
| --- | --- |
| Focused Flutter suite covering theme, app widgets, Connection, Remote, Songbook, notices | 50 passed |
| Flutter analysis | No issues found |
| Key-safe mobile debug build | Passed |
| APK | `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` |
| Phone emulator | `emulator-5556`; pre-final APK installed with `install -r`, preserving app data. The final APK was built after changing the Queue clear action to the theme error color and was not installed. |
| Visual review | Dark Home and Light Home, Songbook, Search, Queue, Remote, Connection reviewed from emulator screenshots |
| Preference persistence | Light Mode appeared after APK reinstall without data clearing |

The focused tests cover the theme default and toggle, SQLite preference round trip, light surfaces on the major screens, light notices and dialogs, the Search field appearance, and Home widths of 320, 360, 375, 390, 412, and 430 logical pixels at 150% text scaling. Existing focused app, Songbook, Remote, Connection, and notice tests passed in the same run.

## Remaining limits

The emulator review used one phone model; physical phones and every screen-size, text-scale, keyboard, notification, and system appearance combination have not been visually checked. The existing TV application was deliberately not rebuilt or changed. Live V2 playback continuity during a theme switch was not exercised; the theme implementation does not invoke playback or connection commands.
