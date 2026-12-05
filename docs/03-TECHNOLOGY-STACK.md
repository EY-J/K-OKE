# 03 — Technology stack and local tool audit

**Status:** Starter projects now pin build dependencies; their versions and results are in [the Phase 0.5B application report](19-APPLICATION-FOUNDATION.md). [ADR-009](adr/ADR-009-phone-library-tv-playback.md) assigns the persistent SQLite catalog and queue to the phone; the TV keeps only volatile playback/display data. The historical Phase 0 tool audit below is superseded for installation status by that report and [the Phase 0.5A environment audit](18-DEVELOPMENT-ENVIRONMENT.md).

| Layer | Choice | Reason / validation |
| --- | --- | --- |
| Mobile | Flutter + Dart (Android/iOS) | One songbook UI and shared domain logic; native plugins/services likely needed for hosting and network permissions. [ADR-001](adr/ADR-001-flutter-mobile.md). |
| TV | Kotlin + Jetpack Compose for Android TV | Native remote/focus, lifecycle, and media integration. [ADR-002](adr/ADR-002-kotlin-compose-tv.md). |
| Playback | AndroidX Media3/ExoPlayer | Android-native playback; per-device codec checks still required. [ADR-007](adr/ADR-007-media3-playback.md). |
| Catalog and queue | SQLite on phone; no permanent TV catalog or queue store | Transactions, indexes, offline search and queue revisions. [ADR-009](adr/ADR-009-phone-library-tv-playback.md). |
| Transport | Local HTTP range + WebSocket | Media transfer separated from control/state. [ADR-005](adr/ADR-005-http-websocket.md). |
| CDG | Dedicated renderer, implementation TBD | CDG graphics are outside the documented Media3 progressive container list. |

## Phase 0 tool audit (historical)

Git 2.53.0, Temurin OpenJDK 21.0.10, and Node.js 24.15.0 are available on `PATH`. The project directory initially had no files or Git repository; an empty Git repository on `main` was initialized during Phase 0. `gradle`, `adb`, `flutter`, `dart`, `kotlinc`, and `sdkmanager` were not found on `PATH`; `ANDROID_HOME`, `ANDROID_SDK_ROOT`, and `FLUTTER_ROOT` were unset. A missing command does not prove an SDK is absent from every disk location. Android Studio, Xcode, and physical devices were not verified. No dependency installation is part of Phase 0.

## Compatibility notes

Media3 lists MP4, Matroska, and MP3 as progressive containers, while decoding of the contained audio/video samples depends on Android platform decoders and the specific device. Supported container does not mean supported file or smooth playback. MP3 seeking may have restrictions. See [Media3 supported formats](https://developer.android.com/media/media3/exoplayer/supported-formats).

Android foreground hosting needs a service design that matches an allowed foreground service type and current platform limits; do not label a file server as media playback merely because it sends media. See [Android foreground service types](https://developer.android.com/develop/background-work/services/fgs/service-types). Apple says iOS apps are typically suspended in the background and provides only limited background modes, so continuous iPhone hosting is unverified: [Apple background execution](https://developer.apple.com/documentation/xcode/configuring-background-execution-modes). Flutter iOS build/device validation requires a macOS/Xcode environment: [Flutter iOS setup](https://docs.flutter.dev/platform-integration/ios/setup).

Starter UI and build package versions are recorded in `19-APPLICATION-FOUNDATION.md`. SQLite binding, Flutter state-management library, HTTP server, WebSocket implementation, and supported device OS baselines remain open until the compatibility prototype.
