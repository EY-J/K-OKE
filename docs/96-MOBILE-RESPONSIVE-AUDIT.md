# Mobile responsive design audit — 2026-11-25

## Scope and findings

This audit covers the current Flutter phone UI. It preserves the existing V2 session, karaoke search, queue, and TV behavior. The two confirmed layout defects were a fixed-height Home shortcut that overflowed at 150% text and a search-result action row that overflowed by 30 logical pixels at 320 px with 150% text.

| Screen or component | Existing layout | Finding and correction | Coverage |
|---|---|---|---|
| Home header and search | SafeArea, centered width cap, flexible search field | No defect found; logo and search remained visible | Seven width/height pairs; 320 and ~412 px emulator screenshots |
| Home navigation | Two equal columns; cards were fixed at 88 px | Card text overflowed vertically at 150% scale. Card height now grows with the system text scaler while remaining equal within each row | 320 px at 120%/150%; 320–480 px width pairs; emulator screenshot |
| Discover Songs | Sliding carousel, content-sized card, five shared song rows | No overflow found with five long titles at 150%; autoplay and pagination retained | Five long rows at 320×640; existing swipe/autoplay tests; emulator Home screenshot |
| Songbook | Full-screen modal, lazy scrollable rows and filters | No application defect found. A landscape test had to scroll a lazy row into view before asserting it | 320×640, 480×900 and 640×360 at 150%; modal close and row actions |
| Floating search and results | Flexible input and scrolling results | “Add to queue” action overflowed a 320 px row by 30 px at 150% text. Its width is now capped at 112 px with a two-line label and 48 px minimum target | 320×640 at 150% with keyboard inset; existing search, close, and queue-action tests |
| Queue | SafeArea, lazy sliver list, pinned Clear action | No overflow found for 20 repeated long entries; unique entry IDs retained | 320×640 at 150%; long-list scroll, duplicate and clear-confirmation tests |
| Remote | SafeArea and vertical ListView | No overflow found for long current-song metadata or controls | 320×640 at 100%/120%/150%, 480×900 at 150%, 640×360 landscape |
| Connection and tutorial | SafeArea, ListView and aspect-preserving illustration | No overflow found; actions remain reachable when short | 320×640 at 150%; ~412 px emulator screenshot; existing state/action tests |
| QR scanner and PIN | Scaffold with scanner; material PIN dialog | No fixed-size scanner or protocol changes. Camera framing and the actual PIN dialog were not visually exercised in this audit | Code inspection; emulator paste dialog at 320×640 with keyboard and 150% text |
| Floating notices | Centered width cap of 340 px and safe SnackBar placement | No new defect found; long text remains bounded | 320/360/393/430 px; 150% text; keyboard and bottom-navigation positioning tests |
| Confirmations, loading and errors | Material dialogs and scrollable screen states | Queue clear and emulator paste dialogs fit a short screen; loading and error states remained in their existing containers | 320×640 at 150%; affected widget suites |

## Verification

- Focused Flutter widget suites: **62 passed** across Home/Discover, floating search, Queue/Remote, Connection, Songbook, and notices. These are widget tests, not a claim about every Android device.
- Tested logical widths: **320, 360, 375, 390, 393, 412, 430, 480 px**. Tested heights: **640, 720, 800, 900 px**. Tested text scales: **100%, 120%, 150%**. Tested landscape: **640×360** for Home, Remote, and Songbook.
- `flutter analyze`: **no issues**.
- Key-safe mobile debug build: **passed**, output `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`.
- Installed with `adb install -r` on the identified phone emulator `emulator-5556`; app data was retained. Live visual review covered Home at approximately 412×914 and temporarily at 320×640, plus Connection at approximately 412×914. The emulator size was restored to 1080×2400 physical pixels afterward. Screenshots: [standard Home](screenshots/mobile-responsive-home-412x914.png), compact Home (historical screenshot excluded from public repository), Connection (historical screenshot excluded from public repository).

## Files changed

- UI: `mobile_app/lib/main.dart`.
- Focused tests: `mobile_app/test/discovery_home_test.dart`, `floating_search_test.dart`, `remote_ui_test.dart`, `connection_modal_test.dart`, `songbook/songbook_modal_test.dart`, and `koke_motion_test.dart`.
- Documentation: this report, `PROJECT_STATUS.md`, `CHANGELOG.md`, and the three linked emulator screenshots.

## Remaining limits

Actual QR camera scanning, hardware keyboard variations, all Android display-scale settings, foldables, physical phones, and live visual review of every secondary screen remain unverified. No TV source or network/session behavior changed.
