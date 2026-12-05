# Global mobile motion system — 2026-11-25

Status: **implemented in source and debug APK; live visual acceptance pending**.

## Audit and implementation

| Area | Existing behavior | Motion now used |
| --- | --- | --- |
| Home and secondary screens | Four navigation cards, modal Songbook/Remote/Queue/Connection, scanner route | Shared short route fade/slide; card press scale, material color and border transition; reduced-motion path |
| Discover Songs | Manual horizontal slide and animated dots already worked | Preserved swipe behavior and removed no logic; timing now uses the central motion scale |
| Songbook | Filters, paged rows and local search changed immediately | Category color transition, row press feedback, loading/empty/error transition, list fade during page loads, animated search-clear control |
| Floating search | Home blur and open overlay already existed | Short entrance/exit motion, result-set and loading/error transitions, animated clear control; closing still invalidates pending searches and resets the Home query |
| Queue | TV snapshots replaced rows directly | Per-occurrence `AnimatedList` insertion, removal and reorder by queue-entry ID; current-song and empty-state transitions. No video-ID list keys or optimistic TV state |
| Remote | State labels and icons switched instantly | Play/pause icon transition, current-song and status transition, press feedback, loading/buffering indicator. Progress still reflects the latest TV position directly |
| Connection | Decorative scan illustration already existed | Connected-dot color and label transition, pending/error feedback, reduced-motion handling for the illustration |
| Notifications | Plain and queue-specific SnackBars had different styling | Shared floating success/error presentation using the existing SnackBar entrance/dismissal |

`KokeMotion` centralizes 120/180/230/260/300 ms timings, curves and Android's `MediaQuery.disableAnimations` setting. `KokePressScale`, `KokeStateTransition`, `showKokeScreen`, `kokePageRoute`, `KokeNotice` and `KokeAnimatedItems` avoid separate motion rules for each screen. Animations do not hold or delay queue and playback commands. No animation controller was added to a build method.

The existing phone remote has no Previous or volume adjustment controls; this motion change does not create playback features or alter the V2 protocol. Flutter's standard PIN dialog and QR scanner still use their platform controls. The TV app was not changed.

## Verification

- `flutter analyze`: **pass**, no issues.
- Focused widget group covering motion, Home, Discover, search, Songbook, queue, remote and Connection: **41 passed**. Tests include occurrence-ID list updates, reduced motion, press feedback, notification dismissal, modal navigation, and small-screen layout.
- Key-safe `tools/build-mobile-with-youtube.ps1`: **pass**. APK: `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`.
- APK installation, physical phone feel, frame-rate measurement and live two-phone animation review: **not tested**.

## Changed files

Created `mobile_app/lib/koke_motion.dart`, `mobile_app/lib/koke_animated_items.dart`, `mobile_app/test/koke_motion_test.dart`, and this report. Modified `mobile_app/lib/main.dart`, `mobile_app/lib/remote_screens.dart`, `mobile_app/lib/songbook/songbook_section.dart`, `mobile_app/lib/songbook/songbook_song_row.dart`, `mobile_app/lib/connection_modal.dart`, `mobile_app/lib/connection_tutorial.dart`, `mobile_app/test/remote_ui_test.dart`, and `mobile_app/test/connection_modal_test.dart`. Updated `PROJECT_STATUS.md` and `CHANGELOG.md`.

No session, security, catalog, YouTube API, queue protocol, or TV playback source changed.
