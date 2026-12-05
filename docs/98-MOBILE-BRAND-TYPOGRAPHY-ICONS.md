# Mobile brand typography and rounded icon refinement

Date: 2026-11-26

## What changed

- The Home lockup now pairs a 42 px official microphone logo with a 26 px Sora Bold wordmark. The header uses `K-OKE-header.png`, a transparent cutout already derived by the launcher generator from the unchanged `K-OKE.png` master. Its transparent outer padding is clipped in the 42 px header slot; the visible artwork is not stretched or cropped. The generator now refreshes this Flutter derivative whenever branding assets are regenerated.
- Inter is the global mobile app font through the existing `ThemeData` and shared `KokeType` styles. Sora is limited to the wordmark. Both variable fonts are bundled locally, with their OFL license notices included in the app assets. Flutter's normal fallback handles glyphs outside the bundled fonts.
- Mobile controls now use Flutter's built-in rounded Material icon variants. Home uses `auto_stories_rounded`, `settings_remote_rounded`, `queue_music_rounded`, and `cast_connected_rounded`; all retain their prior callbacks. Search, theme, Connection, Songbook, Queue, Remote, and notice icons use the same rounded family. Semantic theme tokens continue to supply gold for default Home icons and cyan for interactive actions in Dark and Light Mode. No icon package was added.
- The Home layout, carousel, search, pairing, V2 queue, playback, theme persistence, and TV application were unchanged.

## Files changed

| Area | Files |
| --- | --- |
| Assets/configuration | `mobile_app/pubspec.yaml`; `mobile_app/assets/branding/K-OKE-header.png`; `mobile_app/assets/fonts/Inter.ttf`, `Sora.ttf`, `OFL-Inter.txt`, `OFL-Sora.txt` |
| Mobile UI | `mobile_app/lib/koke_ui_tokens.dart`, `koke_theme.dart`, `main.dart`, `connection_modal.dart`, `koke_motion.dart`, `remote_screens.dart`, `songbook/songbook_section.dart`, `songbook/songbook_song_row.dart` |
| Tests | `mobile_app/test/brand_typography_test.dart`, `koke_theme_test.dart`, `widget_test.dart`, `connection_modal_test.dart`, `floating_search_test.dart`, `remote_ui_test.dart`, `songbook/songbook_section_test.dart` |
| Tooling/docs | `tools/generate-branding.ps1`, `PROJECT_STATUS.md`, `CHANGELOG.md`, this report, `docs/screenshots/brand-dark-home.png`, `brand-light-home.png` |

The fonts were obtained from the [official Google Fonts Inter directory](https://github.com/google/fonts/tree/main/ofl/inter) and [Sora directory](https://github.com/google/fonts/tree/main/ofl/sora), each under the bundled SIL Open Font License. The official logo master was not edited.

## Verification

| Check | Result |
| --- | --- |
| Affected widget tests: branding, both themes, Home/navigation, Search, Connection, Queue/Remote, Songbook, notices | 62 passed |
| Responsive header at 320, 360, 375, 390, 412, 430 logical px and 150% text in both themes | Passed widget checks, no overflow |
| Flutter analysis | No issues found |
| Key-safe mobile debug build | Passed: `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` |
| Branding generator PowerShell parser | Zero syntax errors; full generator was not rerun |
| Installed phone emulator | `emulator-5556`, `adb install -r`; app data preserved |
| Visual evidence | Dark Home (historical screenshot excluded from public repository), Light Home (historical screenshot excluded from public repository); official cutout, wordmark, navigation, and Search/Discover rows visibly aligned |

## Remaining limits

The installed APK was visually reviewed on one phone emulator in both themes. Other mobile screens passed affected widget tests but were not all visually inspected on device after this change. Physical Android phones, iOS, and every font scaling combination remain unverified. The TV app was not built or installed for this mobile-only refinement.
