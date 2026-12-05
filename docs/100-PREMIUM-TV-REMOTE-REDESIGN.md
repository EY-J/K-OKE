# Premium mobile TV Remote redesign

## 2026-11-28 connection status refinement

The old Remote showed its offline text and `session.error` independently, exposing raw `TimeoutException` text from the existing V2 reconnect catch path. Remote now presents one status card between progress and controls. Its messages distinguish unpaired, reconnecting, recoverable network failure, security/re-pair failure, snapshot synchronization, and TV owner activation. The card uses the existing Dark/Light theme and reduced-motion tokens. Its action opens the existing Connection modal; a pending modal prevents duplicate opens.

Remote hides cached current song, progress, and queue count while disconnected or before a fresh authenticated TV snapshot. The existing `canWrite` gate still disables playback commands. Socket loss and a new retry clear stale errors so the active reconnect indicator is accurate; applying a complete authoritative snapshot also clears an obsolete connection error. The separate Connection modal already used sanitized failure copy; no raw exception was displayed there. Queue was not redesigned in this targeted change.

Changed: `mobile_app/lib/remote_screens.dart`, `mobile_app/lib/main.dart`, `mobile_app/lib/feasibility/shared_session.dart`, `mobile_app/test/remote_ui_test.dart`, this report, `PROJECT_STATUS.md`, and `CHANGELOG.md`. The initial focused test run exposed a nullable animation-key compile error, then an offscreen lazy-list expectation; both were corrected. Final runs passed: `flutter test test/remote_ui_test.dart test/koke_theme_test.dart` (32 tests), `flutter test test/shared_session_test.dart test/connection_modal_test.dart` (33 tests), `flutter analyze` (no issues), and `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-mobile-with-youtube.ps1` (success). APK: `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`. It was **not installed**. Live disconnected/reconnect visual review and physical-device behavior remain unverified; no TV code was changed.

**Date:** 2026-11-26<br>
**Status:** Implemented, built, and visually reviewed on the phone emulator. Live playback regression pending.

## UI and behavior

The Remote keeps its close action, TV connection indicator, TV-owned playback metadata, and existing explicit V2 command handlers. Its Now Playing card is more compact and shows the actual upcoming count when no song is current. Idle progress shows 0:00 / 0:00. Restart and Next flank an 84 px Play/Pause control; backward seek, Stop, and forward seek share equal-width buttons. Open Queue shows the live upcoming count. The Remote's Clear upcoming shortcut is gone; the Queue screen retains Clear all and its confirmation.

The idle Play button still sends the existing TV `PLAY` command. `TvSharedPlayback.kt` already handles `PLAY` with no current song by selecting the first eligible queued entry and loading it. No second promotion path was introduced. All UI colors come from the existing Dark/Light theme tokens; motion uses the existing reduced-motion-aware timing and press feedback.

## Verification

- `flutter test -r expanded test/remote_ui_test.dart`: **PASS**, 17 focused tests. They cover connection/idle states, metadata, progress, Play/Pause, Restart, Next, both seeks, Stop, Open Queue, idle queued Play command routing, Queue Clear confirmation and current-song preservation, and layout in both themes at 320, 360, 375, 390, 412, and 430 logical px. Also checked 320 px at 150% text and short landscape scrolling.
- `flutter analyze`: **PASS**, no issues.
- `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-mobile-with-youtube.ps1`: **PASS**. The local key was not printed.
- ADB confirmed `emulator-5556` is the phone and `emulator-5554` is the TV. On the phone only, `am force-stop com.koke.mobile`, `install -r`, and `monkey -p com.koke.mobile 1` succeeded. `pidof` returned a running process. The Home screen (historical screenshot excluded from public repository) and redesigned Remote (historical screenshot excluded from public repository) were visually reviewed.

## Changed files

- `mobile_app/lib/remote_screens.dart`
- `mobile_app/test/remote_ui_test.dart`
- `PROJECT_STATUS.md`
- `CHANGELOG.md`
- `docs/100-PREMIUM-TV-REMOTE-REDESIGN.md`
- `docs/screenshots/koke-remote-home.png`
- `docs/screenshots/koke-remote-redesign.png`

APK: `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`.

## Remaining limits

The emulator visual review used Dark Mode and an idle session with two queued songs. Widget tests covered Light Mode and active playback metadata, but no live TV playback command, audio, or physical-device session was exercised after this UI build. The progress bar remains read-only; the existing relative seek buttons remain the supported seek controls.
