# Phase 11E.2 — emulator connection verification

**Date:** 2026-12-05. **Result:** two debug phone emulators joined the TV; physical devices remain untested.

## Changed files

- `mobile_app/lib/main.dart`: debug-only QR paste field disables keyboard text substitutions.
- `mobile_app/test/connection_modal_test.dart`: asserts the debug input settings.
- `tools/DecodeQr.java` and `tools/probe-v2-emulator-wss.ps1`: decode the actual QR image bounds from the TV UI and invoke the configured Dart runtime for a bounded pinned-WSS probe.
- `tools/connect-emulator-session.ps1`, `README.md`, `tools/README.md`, `docs/08-TROUBLESHOOTING.md`, and `docs/09-DEVELOPER-SETUP.md`: prior bridge helper and usage guidance from the initial Phase 11E.2 work, validated in this continuation.
- `PROJECT_STATUS.md`, `CHANGELOG.md`, and this report: verification record.

## Observed blockers and fixes

1. The TV V2 listener was bound on port **8766**, while its emulator QR advertised `wss://10.0.2.2:18766`. The required host ADB forward `tcp:18766 -> tcp:8766` was absent. The one-shot `tools/connect-emulator-session.ps1` restored and verified it. The user's suggested `18766 -> 18766` mapping would not reach this TV listener. The existing current-user autostart bridge monitor was also absent; it was installed and its registration verified so emulator/ADB restarts can restore the mapping.
2. `Test_Phone_2` initially could not create its AVD snapshot lock in the restricted execution environment. Starting that existing AVD with access to its AVD directory and `-no-snapshot` brought it online without clearing app data. This was a host test-environment issue.
3. ADB text injection altered the raw QR JSON in the emulator-only paste dialog. The dialog now disables autocorrection, suggestions and smart punctuation. The test automation compared the entire pasted QR with the current TV QR before submitting a PIN. The normal camera QR path and production connection protocol were unchanged.
4. The first test phone's existing nickname was already in use by another paired member. The server correctly rejected that duplicate nickname; unique test nicknames completed the profile flow. This was not a pairing rejection.

## Connection evidence

- The current TV QR advertised pinned WSS, required a guest PIN, and passed a certificate fingerprint, TLS and WebSocket upgrade probe. No invitation or PIN value was recorded here.
- Both phone emulators reached the TV through the restored bridge, joined with the current invitation and guest PIN, and showed **Successfully connected to your TV**. The TV displayed **02 PHONES CONNECTED**.
- Both phones opened the Remote screen without an owner-activation warning. Phone 2 was force-stopped and reopened; its saved individual credential reconnected automatically and the TV returned to two connected phones. No app data was cleared.
- No song was added or played in this connection-focused check. Queue writes, video verification, picture and sound were not reaccepted here.
- The monitor was installed only for this Windows user and the emulator bridge. After deliberate removal of the forward, it restored the correct mapping within eight seconds; the TV still showed two connected phones and Phone 2 remained connected. It does not change a physical TV or phone endpoint.

## Production-device boundary

The TV source binds pinned WSS on all interfaces at port 8766. On a physical TV, it selects a Wi-Fi or Ethernet IPv4 address for the QR; the phone verifies the exact QR certificate fingerprint and endpoint. The emulator-only `10.0.2.2:18766` route and ADB forward are not used by physical devices. The physical TV and phones must share a LAN that permits client-to-client TCP 8766; guest Wi-Fi isolation or a blocked local route will prevent joining. Actual hardware network discovery, release-key YouTube restrictions, TV video verification, playback picture and audio still require live acceptance. Source inspection and emulator success cannot guarantee those conditions.

## Focused validation and artifacts

| Check | Result |
| --- | --- |
| `flutter test test/connection_modal_test.dart` | 14 passed |
| `flutter test test/shared_session_test.dart` | 28 passed |
| `flutter analyze` | No issues |
| TV `V2JoinAuthorityTest` | 7 passed |
| TV `V2SessionHubSocketTest` | 26 passed, 1 existing skip |
| Key-safe mobile debug APK | Built; installed with `adb install -r` on both phone emulators |
| Key-safe signed mobile release APK | Built; Android SDK signature and package checks passed |
| Existing signed TV release APK | Not rebuilt; Android SDK signature and package checks passed; timestamp is later than current TV pairing source |

Release APKs: `mobile_app/build/app/outputs/flutter-apk/app-release.apk` (`com.koke.mobile` 1.0.0/code 1) and `tv_app/app/build/outputs/apk/release/app-release.apk` (`com.koke.tv` 0.5.0/code 1). These release APKs were **not** installed in this emulator verification.

For the physical test, install only with a compatible signer while preserving existing data. Confirm the TV QR uses a LAN address on port 8766, scan a fresh QR on each phone, enter the displayed guest PIN locally, use distinct singer nicknames, confirm two connected phones, then test saved-credential reconnect and ordinary queue/Remote controls. If a release device cannot add a verified video, check the TV release-certificate YouTube API restriction and TV Internet without weakening video eligibility or authentication.
