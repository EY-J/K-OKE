# 18 — Development environment and Android TV emulator

**Audit:** 2026-11-16, Windows PowerShell, K-OKE Phase 0.5A. This is a historical installation and configuration snapshot, not current status. The toolchain and TV AVD were subsequently configured; see [Phase 0.5B results](19-APPLICATION-FOUNDATION.md). Status values in the snapshot are **READY**, **NEEDS CONFIGURATION**, **MISSING**, and **NOT VERIFIED**.

## Findings

| Requirement | Status | Observed result |
| --- | --- | --- |
| Flutter SDK installed | READY | `%USERPROFILE%\flutter`; absolute-path `flutter.bat --version` reported stable **3.50.0**, framework revision `ab2912035e`, DevTools **2.61.0**. |
| Flutter command in PowerShell | NEEDS CONFIGURATION | `flutter --version` and `flutter doctor -v` by command name were not recognized; `flutter doctor -v` by absolute path flags Flutter binary absent from `PATH`. |
| Dart SDK installed | READY | Bundled Dart **3.14.0** (`windows_x64`); absolute-path `dart.bat --version` succeeded. |
| Dart command in PowerShell | NEEDS CONFIGURATION | `dart --version` by command name was not recognized; Flutter doctor flags Dart absent from `PATH`. |
| Java/JDK on `PATH` | READY | Temurin OpenJDK **21.0.10+7**; `JAVA_HOME` points to `C:\Program Files\Eclipse Adoptium\jdk-21.0.10.7-hotspot\`. |
| Android Studio installation | READY | Launcher and product metadata found at `C:\Program Files\Android\Android Studio`; product build **AI-262.10968.63.2622.16840690**. Bundled JBR reports Java **25.0.4**. |
| Android Studio launch/IDE setup | NOT VERIFIED | IDE was not launched; `flutter doctor -v` did not show an Android Studio category. Product files alone do not prove the IDE is fully configured. |
| Android SDK location | READY | `%LOCALAPPDATA%\Android\Sdk` (doctor prints `...\sdk`, equivalent on Windows). Flutter detected the location even though `ANDROID_HOME` and `ANDROID_SDK_ROOT` are unset. |
| SDK platform | READY | `platforms\android-37.0` with `android.jar`; package revision 2. This does not establish the minimum SDK for the eventual TV stick. |
| Android Build Tools | READY | **36.0.0** with `aapt2.exe`. |
| Android Platform Tools / ADB | READY | ADB **1.0.41**, Platform Tools **37.0.1-15733141** by absolute path. |
| ADB command in PowerShell | NEEDS CONFIGURATION | `adb version` and `adb devices` by command name were not recognized because Platform Tools are not on `PATH`. |
| Android Command-line Tools | MISSING | No `Sdk\cmdline-tools` directory; `sdkmanager` unavailable. `flutter doctor -v` reports this as an error. |
| Android SDK licenses | NEEDS CONFIGURATION | `flutter doctor -v` reports license status **unknown**. A license file exists, but that is insufficient to claim all required licenses accepted. |
| Android Emulator binary | READY | Emulator **37.2.13.0** detected by Flutter doctor; `emulator.exe` exists. |
| Android TV/Google TV system image | MISSING | Installed image is `android-37.0\google_apis_playstore\x86_64`, a phone image. No `android-tv` or Google TV image found under `system-images`. |
| Android TV AVD | MISSING | `flutter emulators` lists only **Medium_Phone_API_37.0**. Its config names `medium_phone`, 1080×2400, Google Play phone image. It is not a TV substitute. |
| Connected Android devices | MISSING | Absolute-path `adb devices` showed an empty device list. |
| Flutter device enumeration | READY | `flutter devices` lists Windows desktop, Chrome, and Edge; no Android or TV target. |
| VS Code installation and extension files | READY | `code` is on `PATH`; extension directories `dart-code.dart-code-3.146.0` and `dart-code.flutter-3.146.0` exist. Extension activation in the current workspace is not verified. |
| Mobile Flutter project | MISSING | `mobile_app/` contains only its README; no `pubspec.yaml`. |
| Native Android TV project | MISSING | `tv_app/` contains only its README; no Gradle settings or app module. |
| Repository layout | READY | `mobile_app/`, `tv_app/`, `shared/`, `tools/`, `docs/`, and `prototypes/phase-0.5/` exist. |

`flutter doctor -v` completed after invoking the installed binary by absolute path and reported **issues in two categories**: Flutter/Dart `PATH`, and Android toolchain Command-line Tools/license status. The initial sandboxed invocation could not write Flutter's tool-state file outside the repository; a normal-access diagnostic succeeded. That sandbox issue is not evidence of a broken local installation. Doctor also checked network resources successfully; this audit installed no Android TV image or Command-line Tools package.

## Exact manual actions

1. **Add Flutter to the user `PATH`.** In Windows, open **Edit environment variables for your account** → **Path** → **New**, add `%USERPROFILE%\flutter\bin`, save, then open a **new** PowerShell terminal. Run `flutter --version` and `dart --version`. Flutter's [Android setup guide](https://docs.flutter.dev/platform-integration/android/setup) requires the SDK `bin` directory on `PATH`.
2. **Add ADB to `PATH` if command-line device checks are desired.** Add `%LOCALAPPDATA%\Android\Sdk\platform-tools` to the same user `Path`, reopen PowerShell, and run `adb version` and `adb devices`. The SDK itself was already found by Flutter; setting `ANDROID_HOME` to the SDK path is optional unless future tools fail to locate it.
3. **Install Android SDK Command-line Tools.** Open Android Studio → **More Actions → SDK Manager** from the Welcome screen, or **Tools → SDK Manager** from an open project. In **SDK Tools**, select **Android SDK Command-line Tools (latest)**, then **Apply** and complete the installer. This is a manual SDK installation step; it was not performed in this audit.
4. **Review and accept licenses.** In a new PowerShell after Command-line Tools installation, run `flutter doctor --android-licenses`, read each license, accept those you agree to, then rerun `flutter doctor -v`. License status must become resolved before declaring the Android toolchain ready.
5. **Install a TV system image and create a TV AVD.** In Android Studio **Device Manager** (Welcome screen **More Actions → Virtual Device Manager**, or open-project **View → Tool Windows → Device Manager**), choose **Create Device**. Under the **TV** category select an **Android TV** or **Google TV** hardware profile. Choose an **Android TV/Google TV-compatible** system image shown for that profile; download it if the image has a download icon. Do not select the installed `google_apis_playstore` phone image. In **Verify Configuration**, confirm a landscape TV display and the TV profile, then **Finish**. Launch it from Device Manager. Check its TV launcher/navigation and D-pad with the emulator remote or keyboard arrow/Enter/Back keys. [Android's AVD guide](https://developer.android.com/studio/run/managing-avds) describes these screens; [Android TV setup](https://developer.android.com/training/tv/get-started/create) confirms using a TV device definition.
6. **Verify the TV target.** Run `adb devices`, `flutter devices`, and `flutter emulators` after boot. Confirm the running target is the TV AVD and inspect its UI before claiming it ready. An emulator cannot prove behavior on the actual Xiaomi stick.

Installing a TV system image can be a large download, so no image was installed automatically. The exact image/API choice should be based on available TV images and the target stick's Android version; both remain unverified.

## Project preparation after the environment is ready

`mobile_app/` is the verified intended location for a **standard Flutter Application** named `mobile_app`, with the existing K-OKE repository as parent. Keep its current README and do not create a sibling `mobile_app` directory. No Flutter project was initialized in this task. `tv_app/` is the intended location for a **native Kotlin Android TV** project using Jetpack Compose and later Media3/ExoPlayer; no Gradle project was initialized. Keep experiments in `prototypes/phase-0.5/` and production scaffolds in their existing folders. Do not add dependencies before the minimal project and TV AVD are validated.

## Remaining limitations

No Android TV image, running TV emulator, Android phone, or physical stick was available in this audit. No app was built, installed, or tested. Android Studio launch and VS Code extension activation remain unverified. The exact stick model, OS, decoder support, and iOS build setup are outside this environment check and remain open in the [risk register](14-RISK-REGISTER.md).
