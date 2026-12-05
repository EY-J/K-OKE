# Songbook alphabet bottom sheet

**Date:** 2026-11-26<br>
**Scope:** Mobile Songbook filter UI only

## Implementation

The closed **Filter by First Letter** card retains its label, current selection, and chevron. Tapping anywhere on it opens a rounded modal bottom sheet with **All letters** and A–Z in order. Letter selection closes the sheet and calls the existing Songbook filter path. Back or outside dismissal leaves the previous selection unchanged. The sheet uses the centralized Dark and Light theme colors and existing motion feedback. It uses six columns from 360 logical pixels, five below that width, and scrolls on short screens.

## Verification

- `flutter test -r expanded test/songbook/songbook_section_test.dart` — passed, 5 tests. Coverage includes 320, 360, 375, 390, 412, and 430 px widths; Dark and Light themes; ordered letters; selection, reset, dismissal, and short-screen scrolling.
- `flutter analyze` — passed, no issues.
- `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-mobile-with-youtube.ps1` — passed. The key was not printed.
- ADB confirmed `emulator-5556` is the phone and `emulator-5554` is the TV. On `emulator-5556`, `am force-stop com.koke.mobile`, `install -r`, and `monkey -p com.koke.mobile 1` succeeded. `pidof` and `topResumedActivity` confirmed that the phone app reopened.
- Live phone review confirmed the closed field (historical screenshot excluded from public repository), open alphabet sheet (historical screenshot excluded from public repository), and Z-filtered results (historical screenshot excluded from public repository). The TV app was not touched.

## Changed files

- `mobile_app/lib/songbook/songbook_section.dart`
- `mobile_app/test/songbook/songbook_section_test.dart`
- `PROJECT_STATUS.md`
- `CHANGELOG.md`
- `docs/99-SONGBOOK-ALPHABET-SHEET.md`
- `docs/screenshots/songbook-alphabet-closed.png`
- `docs/screenshots/songbook-alphabet-sheet.png`
- `docs/screenshots/songbook-alphabet-selected.png`

## Build artifact and limits

Mobile APK: `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`.

Widget tests covered both themes and narrow/short screens. Live visual review was on one phone emulator in Dark Mode; physical devices, Light Mode on device, and three-button navigation were not checked. No playback, pairing, queue, or TV behavior changed.
