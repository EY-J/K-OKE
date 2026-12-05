# Phase 10.1 — Minimalist Join Shared Session TV UI

## Premium landscape refinement (2026-11-27)

The idle Join Shared Session screen now uses Soft Midnight Navy, a compact official K-OKE logo/header, a larger white-card live QR, cyan shared PIN, an aggregate authenticated-phone count, three D-pad actions, and a compact authoritative playback/Up Next footer. The public screen does not render participant IDs or device details. The existing phone-management action remains available in a dialog with anonymous numbered revoke controls; it still targets the original member IDs internally. The active-player branch also replaces gold interface accents with cyan. QR payload, PIN, countdown, invitation rotation, owner panel, and revocation handlers are unchanged.

Five focused `TvJoinUiPresentationTest` JVM tests passed, including QR decoding, expiry, footer values, and aggregate-only phone projection. The key-safe TV debug APK built at `tv_app/app/build/outputs/apk/debug/app-debug.apk` and was installed with `adb install -r` on the Android TV emulator (`emulator-5554`), preserving app data. One 1920×1080 screen capture confirmed the live QR, PIN, aggregate count, footer, and focused New Invitation action render without clipping; the temporary credential-bearing capture was deleted from both emulator and workspace. A first launch returned to the launcher with an input-dispatch ANR. The QR bitmap path was then changed from roughly 410,000 individual `setPixel` calls to one bulk `setPixels` call; the rebuilt app stayed foregrounded and rendered successfully. The ANR's precise cause is not conclusively established beyond that before/after observation. QR scanning, other D-pad actions, 1280×720 layout, live phone-count changes, and physical-TV readability still require verification.

**Status:** Implemented and built on 2026-11-23. APK installation, TV-screen visual comparison and physical remote navigation are pending.

## Phase 10.1.1 correction (2026-11-23)

Read-only inspection of the running TV emulator (`emulator-5554`, identified by its Android TV model) showed the legacy layout, including the introductory sentence and the oversized JOIN A PHONE panel. Its installed APK SHA-256 did not match the Phase 10.1 build. More importantly, Android's activity dump showed **two `MainActivity` instances in the same task**. The foreground instance logged repeated `BindException` failures for the V2 WSS port. The saved session PIN was therefore visible while `PairingServer.v2Invitation()` correctly returned an empty string because its own secure listener was not ready. The old QR composable returned without drawing for that empty value. This establishes the missing QR's immediate cause without exposing invitation data.

`MainActivity` now uses Android `singleTask` launch mode so reopening the TV launcher reuses its existing activity and secure listener. The join UI renders the actual server invitation through a shared ZXing QR-matrix helper; its output is tested by decoding the generated QR back to the invitation payload. When the WSS listener is unavailable, the screen shows an explicit QR-unavailable state and does not present the PIN as usable. QR generation, WSS readiness, invitation expiry, PIN authentication and certificate checks remain unchanged. No placeholder QR is generated.

The current source already routes the idle TV to the new two-column join layout; the inspected emulator was still running a different APK. The old player branch's introductory sentence and dead JOIN A PHONE label were removed. The join screen's phone empty state is compact, its connected list is scroll-bounded, and the footer now includes actual elapsed/duration values when duration is available. Invitation rotation, owner review and connected-phone management continue to call the existing methods.

**Phase 10.1.1 files:** `tv_app/app/src/main/AndroidManifest.xml`, `tv_app/app/src/main/java/com/koke/tv/MainActivity.kt`, `TvJoinUiPresentation.kt`, new `TvJoinQr.kt`, `tv_app/app/src/test/java/com/koke/tv/TvJoinUiPresentationTest.kt`, this report, `PROJECT_STATUS.md` and `CHANGELOG.md`.

**Verification:** The focused QR/presentation tests passed. The complete TV JVM suite passed (70 tests, 0 failures/errors). The key-safe TV debug build passed. The merged debug manifest contains `android:launchMode="singleTask"`. New APK: `tv_app/app/build/outputs/apk/debug/app-debug.apk` (10,015,141 bytes; SHA-256 `24DE044FB7A7478C7F3EE4297B374D3CCD4BF1C91F9B721265E54D7D8A53F90E`). It was **not installed**. A live QR scan, D-pad focus, phone join and visual comparison of this exact build remain unverified and must not be reported as passed. Install with `adb -s <TV_SERIAL> install -r tv_app/app/build/outputs/apk/debug/app-debug.apk` only when authorized; confirm the TV serial first, since the running Android TV was `emulator-5554` during this investigation.

## Implementation

When no YouTube video is active, the TV now renders a dedicated 16:9 Join Shared Session layout. It has a compact K-OKE wordmark and cyan tagline, a left QR/PIN section, a right Phones Connected panel, three equal action tiles, and a bottom playback/Up Next footer. Navy surfaces, subdued borders and gold/cyan accents follow the approved design description. The existing player branch is left intact when a video is active.

The QR image still uses the existing live `v2Invitation()` payload and ZXing renderer, now with a standard four-module quiet zone. The six-digit PIN remains the TV's existing `v2ManualCode()`. The expiry label reads `expires_at_ms` from the current invitation and counts down each second; it does not change the authoritative ten-minute invitation lifetime or rotate the QR on viewing. Closed or unavailable sessions do not display a fabricated QR or PIN.

The right panel uses a read-only list of **currently authenticated sockets** from the existing V2 hub. This avoids labeling offline saved members as connected. The Connected Phone action opens a local management dialog listing existing paired member IDs, their online/offline status and the existing per-phone revoke action. New Invitation calls the existing rotation method. TV Owner Review opens the existing PIN-protected owner panel. The three actions reuse the established `Tile` focus and Enter behavior; Back closes owner/phone panels or returns to the TV launcher from the default join screen.

Playback footer values come from the current TV source/state and TV-owned upcoming queue. No V1 listener, protocol, QR token, PIN authentication, WSS certificate pinning, eligibility checks, queue mutation, playback revision, or YouTube IFrame code was changed. No phone source changed.

## Changed files

- `tv_app/app/src/main/java/com/koke/tv/MainActivity.kt` — join layout, existing action wiring, connected-phone dialog, countdown rendering and QR quiet zone.
- `tv_app/app/src/main/java/com/koke/tv/TvJoinUiPresentation.kt` — read-only projection of the live invitation, PIN, connected IDs and footer state.
- `tv_app/app/src/main/java/com/koke/tv/PairingServer.kt` and `V2SessionHub.kt` — read-only connected-ID accessors; authentication and tracking logic unchanged.
- `tv_app/app/src/test/java/com/koke/tv/TvJoinUiPresentationTest.kt` and `V2SessionHubSocketTest.kt` — deterministic invitation/PIN/countdown/footer and live connected-ID assertions.
- `PROJECT_STATUS.md`, `CHANGELOG.md`, and this report.

## Verification

| Check | Result |
| --- | --- |
| Focused join-presentation and V2 socket tests | PASS |
| Full TV JVM suite | PASS: 69 tests, 0 failures/errors |
| Key-safe TV debug build | PASS: `tools/build-tv-with-youtube.ps1` |
| New layout on a visible TV/emulator | NOT TESTED: APK was not installed |
| Actual D-pad focus/Back and connected-phone management on device | NOT TESTED: requires installation |
| Physical Android TV | NOT TESTED |

APK: `tv_app/app/build/outputs/apk/debug/app-debug.apk` (10,013,763 bytes; SHA-256 `763D507FD3EDAEE6D7885D88EF6ED5AE3EF9C8F5454E08B43E66B1C31E481F42`). The full TV JVM suite and key-safe build were rerun successfully after the final focus refinement.

## Manual acceptance after installation

Install with `adb -s <TV_SERIAL> install -r tv_app/app/build/outputs/apk/debug/app-debug.apk` without clearing app data. Open the TV app and verify the QR is scannable, the displayed PIN matches the active session, and the countdown decreases. Join and disconnect a phone to check the right-panel count and ID. Use the remote D-pad to focus New Invitation, TV Owner Review and Connected Phone, then use Enter and Back. In the management dialog, verify that revoking a selected phone uses the existing action. Confirm footer playback status and Up Next count during a queued song. Do not expose the PIN or invitation payload in screenshots or logs.
