# Developer setup (Windows)

K-OKE has a Flutter Android phone app and a Kotlin/Compose Android TV app. This repository does not pin a Flutter SDK version; `mobile_app/pubspec.yaml` requires Dart `^3.14.0`. The checked Android configuration uses Gradle **9.5.0**, Android Gradle Plugin **9.3.1**, Kotlin **2.4.20** for TV, compile SDK **37**, and Java/Kotlin target **17**. Use a JDK compatible with the installed Android Gradle Plugin, then verify with the wrapper rather than guessing from a system default.

## Install tools

1. Install [Git for Windows](https://git-scm.com/install/win).
2. Install [Flutter](https://docs.flutter.dev/install) and set up [Android development](https://docs.flutter.dev/platform-integration/android/setup). Put `flutter` on `PATH` and run `flutter doctor`.
3. Install [Android Studio](https://developer.android.com/studio/install) with the Android SDK, command-line tools, platform 37 and required build tools. Configure a compatible Java/JDK installation.
4. Optionally install [VS Code](https://code.visualstudio.com/docs/setup/windows) with the Flutter and Dart extensions. Open the repository root in the editor.
5. Check `git --version`, `java -version`, `flutter doctor`, and `adb devices`. Android SDK and Flutter paths belong in ignored local configuration, never in public docs or commits.

## Open, analyze and test

```powershell
cd <KOKE_REPOSITORY>
Push-Location mobile_app
flutter pub get
flutter analyze
flutter test test/youtube_search_api_test.dart
Pop-Location
Push-Location tv_app
.\gradlew.bat :app:testDebugUnitTest --tests com.koke.tv.TvJoinUiPresentationTest --quiet
Pop-Location
```

Choose tests for the changed component; do not treat one focused test as a full regression run. Source is under `mobile_app/lib/` and `tv_app/app/src/main/java/com/koke/tv/`. Historical reports and accepted ADRs are under `docs/` and `docs/adr/`; check [AGENTS.md](../AGENTS.md) before editing.

## Local API configuration and debug builds

The key-safe scripts require ignored local API configuration: `mobile_app/.env.youtube.json` with a `YOUTUBE_API_KEY` JSON string and `tv_app/.env.youtube-tv.txt` with the TV-specific key. Configure restricted keys privately; never paste them into Git, test output or documentation. Do not modify a real local file merely to run an unrelated check.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-mobile-with-youtube.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-tv-with-youtube.ps1
```

Debug outputs are `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` and `tv_app/app/build/outputs/apk/debug/app-debug.apk`. For development emulators, start the TV and phone AVDs, then run `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\connect-emulator-session.ps1` from the repository root. The helper finds the TV by Android TV features, lists running phone emulators, refuses host-port conflicts, and checks the `18766 -> 8766` bridge. Use `-TvSerial emulator-XXXX` only when several TV emulators are running. Then scan the TV's **current** QR and enter its guest PIN on each phone; do not reuse an expired invitation. The optional [bridge monitor](../tools/README.md) restores forwarding after ADB/emulator restarts. Real devices use direct LAN WSS on 8766. Production signing uses separate existing keystores outside Git and the local `Initialize`, `Validate`, `Build` helper; see [release builds](11-BUILD-RELEASE.md). Do not publish a debug build as a production release.
