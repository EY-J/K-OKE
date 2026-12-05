# 12 — Build and deployment

**Status:** Flutter mobile and native Android TV Phase 0.5C prototypes build as debug APKs, install, and run on their emulators. Release builds, signing assets, CI, and physical installation remain unverified or absent. See [Phase 0.5C build and runtime results](20-EMULATOR-INTEGRATION-FEASIBILITY.md); [Phase 0.5B](19-APPLICATION-FOUNDATION.md) and [Phase 0.5A](18-DEVELOPMENT-ENVIRONMENT.md) are historical snapshots.

## Planned development environments

On Windows, install supported Flutter/Dart and Android SDK tools for the Android phone and TV paths, then run `flutter doctor -v` and `adb version`. Use a Gradle wrapper generated with the Android TV project, rather than relying on a global Gradle. iOS building and physical-device validation require macOS with Xcode per [Flutter's iOS setup](https://docs.flutter.dev/platform-integration/ios/setup). Select SDK/API versions after inspecting the exact TV stick and current tool compatibility; pin versions in generated project files and this document.

## Planned build/release flow

1. Build/debug with synthetic or rights-cleared fixture media. Keep personal libraries outside the repository and installer.
2. Run automated unit/protocol/database tests, static analysis, and physical-device smoke tests.
3. Record build tool versions and device matrix. Sign Android/iOS packages with credentials held outside Git.
4. For personal deployment, install on owned devices and verify local-network permissions and pairing. Any public distribution requires separate content-rights and store-policy review.

## Starter build commands

In `mobile_app/`: `flutter pub get`, `flutter analyze`, `flutter test`, `flutter build apk --debug`. The successful mobile APK is `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`. The build uses NDK 28.2.13676358 and compile SDK 37. In `tv_app/`: `.\gradlew.bat assembleDebug --console=plain`; the successful TV APK is `tv_app/app/build/outputs/apk/debug/app-debug.apk`. Install and launch it with the `adb -s emulator-5554` commands in [the application report](19-APPLICATION-FOUNDATION.md). `tv_app/local.properties` is a local ignored SDK path file; it is not a portable repository setting.

Do not treat a successful compile or emulator launch as evidence of physical-device codec or background-host support.

## Phase 0.5C emulator bridge

Run `adb devices` to identify the active TV and phone serials. From the repository root, run `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\emulator-bridge.ps1 -TvSerial <tv-serial> -PhoneSerial <phone-serial>`. The script sets development-only host ports 18765 (TV WebSocket) and 19000 (phone HTTP); recreate the forwards after emulator restarts. Install and launch both debug APKs using the exact commands and test sequence in [the integration report](20-EMULATOR-INTEGRATION-FEASIBILITY.md). The native LAN path and release configuration still require physical-device testing.
