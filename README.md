# K-OKE

K-OKE is a two-device karaoke application. The Android phone searches for karaoke videos, browses an offline Songbook, and acts as a shared remote. The Android TV hosts the session, owns the queue and playback state, and plays video through the **official YouTube IFrame Player API**.

Its purpose is to let several people choose songs from their own phones while one TV maintains the shared order and karaoke playback.

> **Current system:** V2-only, certificate-pinned WSS between Android phones and the TV. Older V1 phone-owned queue and plaintext-pairing reports are historical. See [ADR-025](docs/adr/ADR-025-v2-only-session-and-v1-retirement.md) and [current project status](PROJECT_STATUS.md).

For a new ChatGPT or coding session, start with the [current project context](docs/105-CHATGPT-PROJECT-CONTEXT.md), [agent instructions](AGENTS.md), [status](PROJECT_STATUS.md), and the affected source files.

## Contents

- [Features and app roles](#features-and-app-roles)
- [Connection and multiple phones](#connection-and-multiple-phones)
- [Technology and architecture](#technology-and-architecture)
- [Compatibility](#compatibility)
- [Install and use K-OKE](#install-and-use-k-oke)
- [Troubleshooting](#troubleshooting)
- [Repository map](#repository-map)
- [Developer setup and debug builds](#developer-setup-and-debug-builds)
- [Release record and signing](#release-record-and-signing)
- [Documentation](#documentation)
- [Verification and publication limits](#verification-and-publication-limits)

## Features and app roles

| Phone (`mobile_app`) | TV (`tv_app`) |
| --- | --- |
| Ordinary-title/artist YouTube karaoke search with karaoke-focused query expansion and metadata screening | Automatic fresh-session opening; TV-local owner PIN for administration |
| Offline Platinum Volume 59 Songbook modal, local search, categories, letter filter, Discover suggestions, and a phone-local My Library with Favorites and TV Recently Played | Live QR invitation, six-digit shared PIN, and aggregate connected-phone count |
| Shared Queue and Remote controls: add using the connected phone's nickname as singer, drag-reorder upcoming, remove own pending requests, confirm clear upcoming, Play/Pause, seek, Replay, Next, Stop; approximate waiting time for own pending songs when timing is known | Authenticated multi-phone V2 WSS session; durable shared queue and current-song record with requester and singer metadata |
| Dark and Light themes; secure reconnect with authoritative snapshot refresh | Automatic first-song start and next-song advancement on real player events; TV-local upcoming-singer wait information |

The phone Songbook is an **offline metadata index**, not a media library or a set of approved YouTube videos. It contains 7,637 distinct entries and retains 7,646 printed-number references from all 78 pages of the owner-provided Platinum Volume 59 PDF. The owner has explicitly authorized distribution of the catalog JSON as a K-OKE project asset. Selecting an entry starts the existing YouTube karaoke search. The PDF, music, video, and lyrics are not bundled. See [the import report](docs/76-COMPLETE-PLATINUM-SONGBOOK-IMPORT.md).

Search results can be added without individual owner approval under [ADR-024](docs/adr/ADR-024-open-karaoke-shared-playback.md) and [ADR-028](docs/adr/ADR-028-automatic-tv-session-readiness.md). Before accepting a new video ID, the TV independently checks YouTube availability and karaoke-related title/channel metadata with its restricted API key. It rejects missing, ambiguous, non-embeddable or revoked videos; metadata cannot guarantee audible karaoke. The obsolete TV Owner Review screen remains retired.

Discover Songs shows up to five songs in each of eight categories. Kids & Family and Worship Songs are no longer Discover categories; their entries remain in the Songbook. When both sources are available, each category alternates between cached online recommendations and offline Songbook picks as it reappears. Local history favors songs not shown recently across launches. Missing online category caches populate gradually within a six-search daily background budget; Trending Now retains its separate chart cache. Selection itself makes no YouTube request and never queues a song; choosing a row opens the existing karaoke search.

## Connection and multiple phones

1. On a genuinely fresh installation, the TV opens its shared session automatically and shows a secure QR invitation and separate six-digit shared PIN once pinned WSS is ready. The invitation expires after **10 minutes**; a new invitation invalidates the old one. Ordinary restart restores the session, while an explicitly ended session requires a TV-local Owner PIN action to reopen. A configured TV API key is required for shared writes.
2. A phone scans the QR, verifies the TV certificate identity, enters the shared PIN, and joins over WSS. The phone keeps its own secure credential for reconnecting. Additional phones join the same TV-owned session. Manage Phones on the TV lists connected and offline paired phones separately and confirms before revoking access.
   Each phone retains only one TV/session pairing. Scanning a different TV or a new session on the same TV is blocked until the user explicitly taps **Unpair** in Connection, including while offline or after the saved session ends or expires. A refreshed QR for the same session and saved-credential reconnect remain available. An unreadable saved pairing requires explicit Unpair recovery.
3. Phones submit authenticated queue and playback commands with command IDs and expected revisions. The TV validates, persists, and broadcasts authoritative snapshots. Phones display TV state; they do not own a competing queue.
4. When the first eligible song is added while idle, the TV atomically promotes it to current and loads the existing IFrame player. The TV advances once on a genuine `ENDED` event. Only an actual player event confirms `PLAYING`; that status alone does not prove audible sound.

Stage Mode shows the singer when the current song explicitly names one. If playback fails, the TV can retry that song or skip through its authoritative queue; known temporary startup failures receive one automatic retry before the recovery controls appear.

The phone's Connection screen shows the current singer nickname in a profile card. Editing it updates the TV session profile; new song requests use the updated nickname while existing queue entries retain their stored singer.

The TV's current song and upcoming queue survive TV process recreation. Reconnection requests the latest TV snapshot. Duplicate and stale commands remain rejected. The old V1 listener is not a fallback.

An additional phone scans the current TV QR and enters the separate shared PIN, then receives its own authenticated credential and the same TV snapshot. The owner can manage paired phones locally and revoke access with Owner PIN authorization. A participant may add TV-verified karaoke results after shared playback is ready; there is no per-song owner approval step. See the [step-by-step connection guide](docs/06-CONNECTION-GUIDE.md) and [user guide](docs/07-USER-GUIDE.md).

## Technology and architecture

| Layer | Implementation |
| --- | --- |
| Phone | Flutter/Dart UI, Android identity bridge, local SQLite Songbook/Favorites/cache |
| TV | Kotlin/Jetpack Compose, Android TV Leanback launcher, persistent TV state |
| Transport | Authenticated V2 WebSocket over TLS with TV certificate pinning and authoritative snapshots |
| Playback | Existing Android WebView with the official YouTube IFrame Player API |
| Build | Gradle 9.5.0, Android Gradle Plugin 9.3.1, TV Kotlin 2.4.20, compile SDK 37 |

The TV is the sole queue/playback authority. Phones submit command IDs and expected revisions; the TV validates, persists and broadcasts committed state. See [architecture and sequence diagrams](docs/12-ARCHITECTURE.md).

## Compatibility

The checked release APKs target Android API 36. The phone requires Android **7.0/API 24** or newer; the TV requires Android **6.0/API 23** or newer with the Android TV Leanback launcher. Both need Internet for YouTube functions and a reachable local network for pinned WSS; the phone uses Camera for QR scanning. These are configured minima, not physical-device certification. See [ABIs, permissions and device limits](docs/03-COMPATIBILITY.md).

## Install and use K-OKE

The signed APKs are build outputs and are **not committed to this source repository**. Download both assets from the [device-acceptance pre-release](https://github.com/EY-J/K-OKE/releases/tag/koke-2026.12.05-rc1), verify them against its `SHA256SUMS.txt`, and follow [phone installation](docs/04-PHONE-INSTALLATION.md), [TV installation](docs/05-TV-INSTALLATION.md), then [connection and PIN instructions](docs/06-CONNECTION-GUIDE.md). The [user guide](docs/07-USER-GUIDE.md) covers Discover, karaoke search, Songbook, My Library, Queue, Remote and Stage Mode. Do not clear app data or uninstall an existing installation as a routine update; a debug-signed app cannot be replaced in place by a differently signed release APK.

For a Xiaomi Mi TV Stick, install **Send files to TV** on the phone and stick, choose **Receive** on the stick, then send the verified TV APK from the phone. Open the transferred APK on the stick and approve Android's installation prompt for the app opening it. Keep the phone and stick on the same reachable Wi-Fi for pairing; see the [TV installation guide](docs/05-TV-INSTALLATION.md) for the complete steps and signing/update cautions.

## Troubleshooting

For QR/PIN, disconnected phones, stale queue revisions, YouTube errors and installation failures, use the [troubleshooting guide](docs/08-TROUBLESHOOTING.md). Physical devices use local WSS on TCP 8766; only emulators need the development ADB bridge. Never disable certificate pinning to fix a connection failure.

## Repository map

| Path | Purpose |
| --- | --- |
| [`mobile_app/`](mobile_app/) | Flutter phone app: Home, search, Songbook, Discover, Connection, Queue, Remote, themes |
| [`tv_app/`](tv_app/) | Kotlin/Compose Android TV app: join UI, compact owner PIN prompts, V2 server, durable queue, WebView player |
| [`tools/`](tools/) | Key-safe builds, emulator WSS bridge, Songbook data tooling, branding generation |
| [`docs/`](docs/) | Implementation reports, test evidence, requirements, and architecture decisions |
| [`docs/adr/`](docs/adr/) | Accepted decisions and supersession history |
| [`shared/`](shared/) | Historical protocol drafts and shared documentation; verify current behavior against V2 source |
| Historical prototypes | Local development experiments are omitted from a first public source snapshot |
| [`PROJECT_STATUS.md`](PROJECT_STATUS.md) | Recent work, verified results, and open acceptance items |

Key source entry points: `mobile_app/lib/main.dart`, `mobile_app/lib/feasibility/shared_session.dart`, `mobile_app/lib/songbook/youtube_search_api.dart`, `mobile_app/lib/remote_screens.dart`, `tv_app/app/src/main/java/com/koke/tv/MainActivity.kt`, `PairingServer.kt`, `V2SessionHub.kt`, `TvSharedQueue.kt`, `TvSharedPlayback.kt`, and `YouTubeWebPlayer.kt`.

## Developer setup and debug builds

Install Git, Flutter/Dart, Android Studio/SDK and a compatible JDK using the [developer setup guide](docs/09-DEVELOPER-SETUP.md). The Flutter SDK version is not pinned in this repository; the phone's Dart SDK constraint is `^3.14.0`. Open the repository root in Android Studio or VS Code. The [Git workflow](docs/10-GIT-WORKFLOW.md) explains selective staging. The owner-authorized catalog is included once at `mobile_app/assets/songbook/platinum-p59-v2.json`, which is the asset declared by the Phone app and needed for a fresh-clone build.

Use the scripts below from the repository root. They consume **Git-ignored local API configuration** and keep the key out of normal build output. Do not paste keys into code, commands, logs, or reports.

- Phone configuration: `mobile_app/.env.youtube.json` with a `YOUTUBE_API_KEY` JSON string. The same restricted key supports karaoke search and the separate Trending Now YouTube music-chart metadata request.
- TV configuration: `tv_app/.env.youtube-tv.txt` with the TV-specific restricted YouTube Data API key.
- Google Cloud package/signing restrictions and setup: [phone API setup](docs/32-YOUTUBE-SONGBOOK-IMPLEMENTATION.md) and [TV API setup](docs/54-TV-OWNER-ENROLLMENT-AND-API-KEY-SETUP.md).

```powershell
# Analyze and test the affected Flutter feature.
Push-Location mobile_app
flutter pub get
flutter analyze
flutter test test/koke_theme_test.dart
Pop-Location

# Build only the app(s) whose source or resources changed.
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-mobile-with-youtube.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-tv-with-youtube.ps1
```

Phone APK: `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`. TV APK: `tv_app/app/build/outputs/apk/debug/app-debug.apk`. For example, a focused TV JVM test runs from `tv_app/` with `.\gradlew.bat :app:testDebugUnitTest --tests com.koke.tv.TvJoinUiPresentationTest --quiet`. Choose tests for the actual change; use full suites when the change or release gate warrants them.

## Release record and signing

Signed release APKs have been built and locally verified: the Phase 11F.1 Phone `com.koke.mobile` **1.0.0** (code 1), **72,351,860 bytes**; the Phase 11E TV `com.koke.tv` **0.5.0** (code 1), **7,354,236 bytes**. Android SDK `aapt` confirmed both packages, versions and SDK metadata; `apksigner` verified Phone v2 and TV v1/v2 signatures. Their public signer fingerprints matched the existing external JKS certificates. Neither APK was installed or published in Phase 11F.2. Confirm the highest code already distributed before choosing a larger code for an update. A release-signed APK cannot update an existing debug-signed installation of the same package in place, so plan data migration or use a separate test device.

Release builds require an existing keystore **outside this repository** and four environment variables per application. The existing JKS files are `D:\KOKE_SIGNING\koke-phone-release.jks` (alias `koke-phone`) and `D:\KOKE_SIGNING\koke-tv-release.jks` (alias `koke-tv`). The local helper below supplies these paths and aliases. CI may supply the same variables from a secret store; never put passwords in Git or command-line arguments:

| Phone | TV | Purpose |
| --- | --- | --- |
| `KOKE_MOBILE_RELEASE_STORE_FILE` | `KOKE_TV_RELEASE_STORE_FILE` | Absolute path to the existing keystore |
| `KOKE_MOBILE_RELEASE_STORE_PASSWORD` | `KOKE_TV_RELEASE_STORE_PASSWORD` | Keystore password |
| `KOKE_MOBILE_RELEASE_KEY_ALIAS` | `KOKE_TV_RELEASE_KEY_ALIAS` | Signing key alias |
| `KOKE_MOBILE_RELEASE_KEY_PASSWORD` | `KOKE_TV_RELEASE_KEY_PASSWORD` | Signing key password |

The phone and TV use separate signing identities. Neither build falls back to the debug signer. Missing credentials, a missing or repository-local keystore, an invalid JKS password, or an incorrect alias/key password fail the release validation task with a generic error. Debug signing remains separate. The build scripts never generate keystores.

For local Windows builds, use the existing keystores with `tools/release-signing-local.ps1`. If password files are not already present, run **Initialize** yourself and enter each password at its masked prompt. It writes only Windows DPAPI-encrypted password files to `D:\KOKE_SIGNING` (`koke-phone-store-password.dpapi`, `koke-phone-key-password.dpapi`, and corresponding `koke-tv-*` files). Those files are outside Git and decryptable only with the same Windows user profile on this machine. Back up the keystores and passwords privately; DPAPI files alone are not portable. Initialization refuses to overwrite existing password files. Both local `Validate` commands passed on 2026-12-02.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\release-signing-local.ps1 -App Mobile -Action Initialize
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\release-signing-local.ps1 -App TV -Action Initialize
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\release-signing-local.ps1 -App Mobile -Action Validate
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\release-signing-local.ps1 -App TV -Action Validate
```

Validation reads each JKS and private-key alias with the entered passwords without producing an APK or printing credentials. The helper restores the process environment afterward. For a later build, revalidate and use the helper to call the existing key-safe build scripts:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\release-signing-local.ps1 -App Mobile -Action Build
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\release-signing-local.ps1 -App TV -Action Build
```

For CI or an already configured process environment, the original key-safe scripts still accept the same four environment variables per app:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-mobile-with-youtube.ps1 -Release
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-tv-with-youtube.ps1 -Release
```

Outputs: `mobile_app/build/app/outputs/flutter-apk/app-release.apk` and `tv_app/app/build/outputs/apk/release/app-release.apk`. Verify every newly built artifact with Android SDK `apksigner verify --verbose --print-certs`, inspect its package/version with SDK tooling, and compare the signing certificate with the intended release certificate. A phone app bundle was not built in this phase. See the detailed [release record and commands](docs/11-BUILD-RELEASE.md).

The phone key is supplied from ignored `mobile_app/.env.youtube.json`; the TV key is supplied from ignored `tv_app/.env.youtube-tv.txt`. The keys are embedded in their client APKs and cannot be treated as private after distribution. Before distribution, restrict each key to YouTube Data API v3 and its installed Android package plus the **release app-signing certificate SHA-1** in Google Cloud. The phone and TV requests already send `X-Android-Package` and `X-Android-Cert`. For direct APK installs, use the APK signer; for Google Play installs, use the certificate Play uses to sign delivered APKs, which may differ from the upload key. Record SHA-256 fingerprints too for independent artifact and certificate verification. Google Cloud restrictions require separate owner action. See [Android signing](https://developer.android.com/studio/publish/app-signing) and [Google API key restrictions](https://cloud.google.com/docs/authentication/api-keys).

The phone stores its V2 credential under Android `noBackupFilesDir`; the TV disables Android backup. Phone library data may follow Android's normal app-data backup policy. Release shrinking/obfuscation was left unchanged because WebView, WebSocket, and Flutter plugin behavior has not been validated in a signed release. Physical phone/TV pairing, search, queue, playback, and update behavior still require acceptance testing before distribution.

Before installing, run `adb devices` and check each device's model. Emulator serial assignments can change. Install with `adb -s <SERIAL> install -r <APK>` only when signatures are compatible and the update is authorized; do not uninstall or clear data as a routine update.

Android emulators require an ADB bridge from host `tcp:18766` to the TV's WSS port `tcp:8766`. Run `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\connect-emulator-session.ps1` after starting the emulators to discover the TV and verify the bridge. [The optional monitor](tools/README.md) can restore it after ADB/emulator restarts. The QR's advertised port is **18766**, while the TV listener's actual port is **8766**. Physical devices use direct local-network WSS on port 8766 and do **not** need ADB forwarding. Both devices need a LAN that permits direct traffic and local discovery. See [connection reliability](docs/104-V2-CONNECTION-RELIABILITY.md).

## Branding and UI

The authoritative logo is [`mobile_app/assets/branding/K-OKE.png`](mobile_app/assets/branding/K-OKE.png). Regenerate launcher icons and the Android TV banner with `tools/generate-branding.ps1` only when the original artwork changes. Mobile colors and theme persistence live in `mobile_app/lib/koke_theme.dart`; the TV join layout is in `MainActivity.kt`. The current TV join screen uses the live QR/PIN, a count-only phone panel, and D-pad actions; it does not show individual participant IDs. See [the TV UI report](docs/78-MINIMALIST-TV-JOIN-SHARED-SESSION.md).

## Documentation

The repository uses written guides and tutorials without application screenshot galleries. Start with the installation and connection guides, then use the user guide for Songbook, search, Queue, Remote and TV Stage Mode.

The reader guides are [overview](docs/01-OVERVIEW.md), [features](docs/02-FEATURES.md), [compatibility](docs/03-COMPATIBILITY.md), [phone installation](docs/04-PHONE-INSTALLATION.md), [TV installation](docs/05-TV-INSTALLATION.md), [connection](docs/06-CONNECTION-GUIDE.md), [user guide](docs/07-USER-GUIDE.md), [troubleshooting](docs/08-TROUBLESHOOTING.md), [developer setup](docs/09-DEVELOPER-SETUP.md), [Git workflow](docs/10-GIT-WORKFLOW.md), [release builds](docs/11-BUILD-RELEASE.md), and [architecture](docs/12-ARCHITECTURE.md). The [current project status](PROJECT_STATUS.md) and [Phase 11G cleanup report](docs/111-PHASE-11G-REPOSITORY-CLEANUP.md) describe the published source. For decisions, use the [ADR index](docs/adr/README.md); older reports remain historical evidence and may describe superseded paths.

## Verification and publication limits

The latest debug APKs were built, installed with `-r`, and reopened on role-verified emulators. That installation check did **not** verify pairing or playback for those exact builds. The revised TV join screen was visually checked at 1920×1080; fresh QR scanning, every D-pad action, and 1280×720 layout still need live checks. Physical Xiaomi TV Stick and phone compatibility remains unverified. Android TV emulator audio has been intermittent, so only direct human listening establishes audible playback.

iOS V2 is not implemented or verified. Do not infer iOS support from the Flutter phone source.

Release APK signatures were verified locally, but Google Cloud release-certificate restrictions and physical-device acceptance remain pending. The owner explicitly authorized distribution of the catalog and K-OKE branding; no source license was invented. The device-acceptance APKs remain pre-release candidates until live testing. Follow the [Git workflow](docs/10-GIT-WORKFLOW.md) and review [current status](PROJECT_STATUS.md) before distribution.

For the most recent evidence, read [PROJECT_STATUS.md](PROJECT_STATUS.md). For architecture, start with [ADR-024](docs/adr/ADR-024-open-karaoke-shared-playback.md), [ADR-025](docs/adr/ADR-025-v2-only-session-and-v1-retirement.md), [ADR-027](docs/adr/ADR-027-complete-platinum-songbook-index.md), and the [ADR index](docs/adr/README.md). Older phase reports are retained as history and may describe superseded behavior. See [CONTRIBUTING.md](CONTRIBUTING.md) for contribution and content-rights rules.
