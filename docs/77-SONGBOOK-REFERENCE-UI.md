# Songbook reference-image UI refinement

**Status:** Implemented in Flutter source; APK installation and visual acceptance on a phone remain pending (2026-11-23).

The owner-supplied screenshot is the visual target. The existing full-screen Songbook modal now has a compact SONGBOOK heading and subtitle, three equal-width category buttons (All, OPM, International), a full-width search field, one full-width first-letter dropdown, a divider and SONG RESULTS rows. Navy surfaces, blue-gray selected controls, gold source numbers, white titles and muted artist text follow the reference. The close action is in the Songbook header; Android Back still closes the dialog.

All is selected whenever the modal opens. It includes the entire Phase 9.1 catalog, including Visayan, Ilocano and Needs review records, so no previously imported entries are hidden. OPM and International apply their respective category filters. The dropdown offers All letters and A–Z. Category, letter and text filters continue to combine in the existing repository. Results retain 50-row pagination and original printed numbers; additional consolidated source numbers remain visible beneath the artist. The trailing search icon and row tap both return the selected metadata to the existing karaoke-focused YouTube search. No example songs are included in application source or assets.

The TV, V2 queue, pairing, database schema and direct phone search were not changed. The reference screenshot's example records are illustrative only; the app reads its real offline SQLite catalog.

## Files changed

- `mobile_app/lib/songbook/songbook_section.dart` — reference layout, category buttons, dropdown and result rows.
- `mobile_app/lib/songbook/songbook_modal.dart` — compact modal chrome and close action placement.
- `mobile_app/test/songbook/songbook_section_test.dart` — category, combined filter, result and small-screen layout checks.
- `mobile_app/test/songbook/songbook_modal_test.dart` — per-song search icon action, scrolling and close checks.
- `README.md`, `PROJECT_STATUS.md`, `CHANGELOG.md`, and this report — user-facing documentation.

## Verification

- Focused Songbook widget tests: **PASS**, four tests covering default All, three category buttons, combined category/letter/text filtering, source number and artist, search icon, long-title wrapping on a 320 px phone, modal scrolling, X and system Back.
- Full Flutter suite: **PASS**, 61 tests.
- `flutter analyze`: **PASS**, no issues.
- `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-mobile-with-youtube.ps1`: **PASS**. The script kept the local YouTube key out of build output. APK: `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` (207,514,947 bytes).

No APK is installed by this task. Live touch behavior and visual comparison on an Android phone remain to be checked after installation.
