# Developer setup (Windows)

**Verified owner environment (2026-12-18).** The single project checkout is `D:\KOKE_DEV\Projects\K-OKE`. Flutter 3.50.0 / Dart 3.14.0 and JDK 21 are on C:. The verified build SDK is `%LOCALAPPDATA%\Android\Sdk` (API 37, Build Tools 36.0.0, NDK 28.2.13676358). Set `ANDROID_HOME` and `ANDROID_SDK_ROOT` to this SDK, `GRADLE_USER_HOME` to `%LOCALAPPDATA%\KOKE\Gradle`, and `PUB_CACHE` to `%LOCALAPPDATA%\KOKE\Pub`. The emulator runtime and existing AVDs are separate on D:. Use the existing ignored local.properties and IDE environment settings; do not create a duplicate checkout. See the [handoff](105-CHATGPT-PROJECT-CONTEXT.md) for build recovery and the latest emulator results.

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

Choose tests for the changed component; do not treat one focused test as a full regression run. Source is under `mobile_app/lib/` and `tv_app/app/src/main/java/com/koke/tv/`. Active guides and accepted ADRs are under `docs/` and `docs/adr/`; older reports are available from the documentation history link in [the index](README.md); check [AGENTS.md](../AGENTS.md) before editing.

## Local API configuration and debug builds

The key-safe scripts require ignored local API configuration: `mobile_app/.env.youtube.json` with a `YOUTUBE_API_KEY` JSON string and `tv_app/.env.youtube-tv.txt` with the TV-specific key. Configure restricted keys privately; never paste them into Git, test output or documentation. Do not modify a real local file merely to run an unrelated check.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-mobile-with-youtube.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-tv-with-youtube.ps1
```

Debug outputs are `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` and `tv_app/app/build/outputs/apk/debug/app-debug.apk`. For development emulators, start the TV and phone AVDs, then run `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\connect-emulator-session.ps1` from the repository root. The helper finds the TV by Android TV features, lists running phone emulators, refuses host-port conflicts, and checks the `18766 -> 8766` bridge. Use `-TvSerial emulator-XXXX` only when several TV emulators are running. Then scan the TV's **current** QR and enter its guest PIN on each phone; do not reuse an expired invitation. The optional [bridge monitor](../tools/README.md) restores forwarding after ADB/emulator restarts. Real devices use direct LAN WSS on 8766. Production signing uses separate existing keystores outside Git and the local `Initialize`, `Validate`, `Build` helper; see [release builds](11-BUILD-RELEASE.md). Do not publish a debug build as a production release.

## Physical phone to TV emulator testing

The TV emulator's on-screen QR advertises `wss://10.0.2.2:18766`. That address is reachable from a **phone emulator only**. A physical phone on the same reachable Wi-Fi as the Windows laptop needs a companion QR with the laptop's LAN IPv4 address. The local relay forwards raw TCP from that address on port **18767** to the existing loopback ADB forward on **18766**, then to TV port **8766**. TLS terminates on the TV; the Phone still checks the TV certificate pin from the QR and uses the same V2 join protocol. A physical Android TV continues to advertise its own LAN address on port 8766 and needs no relay.

1. Start the TV emulator and K-OKE. Run `adb devices -l` and identify the TV serial. Confirm the laptop and physical phone use the same reachable Wi-Fi/LAN; guest Wi-Fi isolation or a VPN may block the path.
2. From the repository root, run `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\connect-physical-phone-to-tv-emulator.ps1 -TvSerial emulator-XXXX`. The script selects the active Wi-Fi/Ethernet IPv4, refuses ambiguous interfaces and port conflicts, restores the existing ADB forward, verifies the TV's live invitation and pinned WSS through the relay, then displays a **temporary companion QR on the laptop**. If the QR window is not visible, open the temporary image path printed by the helper using Win+R on the laptop. The image is removed when the helper exits and is never saved in the project. The QR contains the TV's live invitation with only its endpoint changed to the laptop LAN address and port 18767. Scan this laptop QR on the physical Phone and enter the current guest PIN shown on the TV. Leave the helper running while using the TV; stopping it closes the relay. Rerun after the QR expires. Use `-LanAddress x.x.x.x` if the laptop has more than one active LAN IPv4.
3. If Windows Firewall blocks the phone, run **Administrator PowerShell** once with `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\set-physical-phone-relay-firewall.ps1 -LanAddress <LAPTOP_LAN_IPV4>`. The helper allows only local-subnet TCP traffic to that exact laptop IP and port 18767 for Windows PowerShell. It does not disable the firewall. If the laptop IP changes, remove the old rule with `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\set-physical-phone-relay-firewall.ps1 -Remove` in Administrator PowerShell, then add a new scoped rule for the current IP.

The on-screen TV QR remains the phone-emulator route; use the laptop companion QR for a physical phone. An already paired Phone may need its existing **Unpair** action before joining a different TV/session. Do not clear app data. The optional `-ProbeOnly` switch checks the relay, QR, certificate pin, TLS and WSS without opening a QR window. This test bridge is for an emulator on a Windows host; it is not part of a production TV installation.
