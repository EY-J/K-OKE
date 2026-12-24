# YT-01.2 — Physical Android TV verification

**Status (2026-11-18, Asia/Shanghai): BLOCKED — no physical TV or Android phone is available through ADB.** This report does not establish Xiaomi Mi TV Stick compatibility. The [YT-01.1 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/30-YOUTUBE-WEBVIEW-RENDERING-DIAGNOSIS.md) contains emulator-only picture and user-confirmed sound evidence.

## Device and package inventory

| Item | Observed result |
| --- | --- |
| Intended TV | Xiaomi Mi TV Stick, as described by the user. Exact model/SKU and Android TV version: **UNKNOWN**. No device properties could be read. |
| Physical Android phone | Model and Android version: **UNKNOWN**. No physical phone was connected. |
| `adb devices -l` | Only `emulator-5554` (Android TV AVD) and `emulator-5556` (phone AVD); no physical serial. `adb mdns services` discovered no wireless-debugging service. |
| TV debug APK | `tv_app/app/build/outputs/apk/debug/app-debug.apk`, 12,512,783 bytes, built 2026-11-18 03:10:36. Package `com.koke.tv`, version `0.5.0` (code 1), min SDK 23, target SDK 36. SHA-256 `C3FE8CBA8E3326D1EE4D077572CE897443670990404B6EBC38112164F569FE94`. |
| Android phone debug APK | `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`, 201,297,628 bytes, built 2026-11-17 23:10:16. Package `com.koke.mobile`, version `1.0.0` (code 1), min SDK 24, target SDK 36. SHA-256 `53C4D17F6179ABB08FF9646ACDCCBF9F94D564144AFA7D5FD4BAE5580C99E453`. |
| Physical installs | **NOT PERFORMED**. Installed versions on the stick and phone: **UNKNOWN**. |

Both APK timestamps follow the newest relevant source edits. These are existing build artifacts; no new build or physical installation was performed for this report.

## Physical test matrix

| Test | Result | Evidence needed to pass |
| --- | --- | --- |
| TV APK installation without clearing data | **BLOCKED** | ADB or supported local installation, package version read back. |
| Android phone APK install/update | **BLOCKED** | Physical Android phone and installed package version. |
| QR pairing on local Wi-Fi | **BLOCKED** | Both devices show connected after scanning the TV QR and confirming the TV. |
| Embeddable karaoke video picture and sound | **BLOCKED** | A genuine karaoke video accepted by the official IFrame player; human sees frames and hears audio on the physical TV. State/time alone do not pass. |
| Phone Play, Pause, forward Seek, backward Seek | **BLOCKED** | Acknowledgements plus observed picture/audio changes on TV. |
| YouTube controls with physical remote | **BLOCKED** | Visible controls respond to remote selection and navigation. |
| D-pad focus/navigation | **BLOCKED** | Focus can enter and leave the player and reach surrounding K-OKE tiles. |
| Back button | **BLOCKED** | Observe whether Back exits player focus, dismisses a prompt, or leaves the app, and whether playback behaves as intended. |
| Phone disconnection/reconnection | **BLOCKED** | TV **Test reconnect** or temporary phone link loss followed by restored connected status. |
| Playback after reconnection | **BLOCKED** | Observe picture/audio and phone commands after control link resumes. |

**Physical visual evidence:** none; only emulator observations were recorded. **Physical logcat errors:** not available because no physical TV was connected; absence of a log is not evidence of an error-free run.

## Installation and test procedure when devices are available

1. Put the Mi TV Stick and an **Android** phone on the same reachable Wi-Fi network. Record the exact TV model, Android version, TV build, phone model/version, and both IP addresses. Avoid a guest network that isolates clients. The current QR code advertises the TV's first non-loopback IPv4 address; if it selects the wrong interface, record the QR endpoint and the actual TV IP before changing code.
2. Enable Developer options and ADB debugging on the stick using its Settings menu. On TV versions that expose **Wireless debugging**, use its pairing-code screen and run `adb pair <tv-ip>:<pairing-port>`, then `adb connect <tv-ip>:<debug-port>`. On versions that expose a legacy network-debugging port, run `adb connect <tv-ip>:<port-shown-on-tv>` (commonly 5555). If neither is available, establish a supported USB ADB connection first; only then can `adb -s <usb-serial> tcpip 5555` be used. The stick's exact debugging options and USB data capability are unverified. Enable USB debugging on the Android phone and authorize the PC. Run `adb devices -l` and identify the two **physical** serials; do not use `emulator-*` serials for this test.
3. From the repository root in PowerShell, set `$tvSerial = '<physical-tv-serial>'` and `$phoneSerial = '<physical-phone-serial>'`. Record device properties with `adb -s $tvSerial shell getprop ro.product.model`, `adb -s $tvSerial shell getprop ro.build.version.release`, and the equivalent phone commands. Use `adb -s $tvSerial shell getprop ro.build.display.id` for the TV build.
4. Install without wiping data: `adb -s $tvSerial install -r .\tv_app\app\build\outputs\apk\debug\app-debug.apk` and `adb -s $phoneSerial install -r .\mobile_app\build\app\outputs\flutter-apk\app-debug.apk`. Do **not** use `-d`, `-k`, `pm clear`, or uninstall as a workaround. If Android reports a signature mismatch or SDK incompatibility, record the failure and stop before any data-removing step. Check installed versions with `adb -s $tvSerial shell dumpsys package com.koke.tv | Select-String 'versionCode=|versionName='` and the same command for `com.koke.mobile` on the phone.
5. Launch with `adb -s $tvSerial shell am start -n com.koke.tv/.MainActivity` and `adb -s $phoneSerial shell monkey -p com.koke.mobile 1`. On the phone choose **Scan TV QR**, grant camera permission, scan the current TV offer, review **Pair with this TV?**, then tap **Pair**. Confirm both screens show connected. The QR offer is short lived; refresh it if expired. The emulator-only ADB bridge script is not part of this physical LAN test.
6. In the phone's **YOUTUBE PLAYER TEST** section, enter a verified genuine karaoke video URL from a source that permits the official YouTube embed and press **PLAY ON TV**. Record the URL/ID, owner, why it is karaoke, and whether the IFrame player accepts it. A successful WebSocket acknowledgement alone does not establish embed permission or playback. Confirm moving picture and audible sound from the TV's actual output. Preserve the official YouTube player controls and branding.
7. Use phone **Pause**, **Play**, and the seek slider in both directions. Check actual frame and sound response, not only reported time. On TV select **Focus player**, then use the physical remote's D-pad, Select and Back. Note focus location, visible controls, Back behavior, and whether K-OKE tiles remain reachable.
8. While a video plays, select TV **Test reconnect** or interrupt the phone's connection briefly. Confirm both devices reconnect and record whether playback continues, pauses, or fails; then repeat one phone Play/Pause/Seek command. A separate phone-hosted Media3 tone test may be run to protect the existing path, using a fresh grant if the old one expired.
9. Capture the playback screen, if permitted, using `adb -s $tvSerial shell screencap -p /sdcard/koke-physical.png` followed by `adb -s $tvSerial pull /sdcard/koke-physical.png .\docs\screenshots\yt012-physical-tv.png`. Avoid capturing the pairing QR or session credentials. Inspect physical TV logs with `adb -s $tvSerial logcat -d -v time | Select-String 'Koke|YouTube|chromium|WebView|MediaCodec|FATAL EXCEPTION'`; redact session data before sharing. A screenshot cannot prove audible output, so record a human listening result separately.

## Outstanding compatibility questions

The stick's OS/API level, WebView version, graphics/video decoder behavior, sound output, remote focus behavior, native-LAN reachability, and post-reconnect player behavior remain unknown. The TV APK requires Android API 23 or newer; the physical device has not been checked against that minimum. This report adds no app source, protocol, player, search, queue, or Media3 changes.
