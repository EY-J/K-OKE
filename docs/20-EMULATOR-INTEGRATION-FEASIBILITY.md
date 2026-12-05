# 20 — Emulator integration feasibility (Phase 0.5C)

**Status:** The core Android emulator workflow was demonstrated on 2026-11-16. Pairing, WebSocket commands, phone-hosted HTTP, Media3 playback, range seeking, explicit disconnect, and controlled session recovery passed. The phone decoded a captured TV QR image with its scanner library; live camera scanning was not tested. This is an emulator prototype, not a physical-device or production security result.

## Scope and implementation

The TV creates a random 24-byte, one-use pairing nonce, a process-local TV ID, and a QR offer that expires after two minutes. It accepts a valid `pair.request` once, creates a random session ID and 32-byte session key, and owns Media3 playback state. The phone shows the TV name for user confirmation, opens the WebSocket, starts a Dart `HttpServer`, generates a 30-second original 440 Hz WAV file, and sends an authenticated media offer. The phone may send `play`, `pause`, and `seek` commands with IDs; the TV acknowledges or rejects each and broadcasts playback status. Heartbeats run every five seconds and the phone attempts session resume after a socket loss. Explicit disconnect revokes the TV session and stops the phone host.

The phone host binds port 9000 on IPv4 and exposes only `/v1/assets/generated-tone-v1`. A random 32-byte bearer grant is required on every request, expires after 15 minutes, and is replaced on reconnect. It supports `GET`, `HEAD`, full `200`, single-range `206`, unsatisfiable `416`, `Content-Length`, `Content-Type: audio/wav`, `Content-Range`, `Accept-Ranges: bytes`, and a fixed fixture ETag. Media3 sends the bearer header on its HTTP requests. The generated fixture is stored in the phone app's temporary directory, contains no commercial content, is 960,044 bytes, and had SHA-256 `43e071519362425fb90a8c9e504e5fcebe69956014e811dbccb725fbfe8c87e2` in this run.

No catalog, user media import, lyrics, cloud relay, iOS build, Android foreground service, or physical-device behavior was implemented or verified here.

## Test environment and build

ADB found TV `emulator-5554` (Android TV API 36) and phone `emulator-5556` (`sdk_gphone64_x86_64`). These IDs were discovered for this run and are not in application source. `flutter devices` did not return a usable result during the initial audit; ADB identified both devices and both APKs installed and launched. The TV-to-phone ping to the phone emulator's `10.0.2.16` Wi-Fi address failed. Direct emulator-to-emulator TCP was not established. [Android emulator networking](https://developer.android.com/studio/run/emulator-networking-address) documents the `10.0.2.2` host loopback alias and instance isolation.

The emulator-only bridge uses ADB forwards from host TCP 18765 to TV WebSocket 8765 and from host TCP 19000 to phone HTTP 9000. Both apps use `10.0.2.2` only when the TV offer declares emulator bridge mode. On a non-emulator, the TV offer and phone media URL use local IPv4 addresses. This does not change the planned local Wi-Fi architecture or prove physical router reachability.

From the repository root, with both emulators already running:

```powershell
adb devices
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\emulator-bridge.ps1 -TvSerial emulator-5554 -PhoneSerial emulator-5556
```

Build and install:

```powershell
# In mobile_app/
flutter pub get
flutter analyze
flutter test
flutter build apk --debug

# In tv_app/
.\gradlew.bat assembleDebug --console=plain

# From repository root
adb -s emulator-5554 install -r tv_app\app\build\outputs\apk\debug\app-debug.apk
adb -s emulator-5556 install -r mobile_app\build\app\outputs\flutter-apk\app-debug.apk
adb -s emulator-5554 shell am start -n com.koke.tv/.MainActivity
adb -s emulator-5556 shell am start -n com.koke.mobile/.MainActivity
```

Both final debug APK builds passed. Flutter analysis reported no issues and five Flutter tests passed. The mobile Gradle build uses already installed compile SDK 37 for all Android library modules because the scanner dependency pins SDK 36 and that SDK was not installed. No additional SDK platform was automatically installed. The Android TV build used Kotlin 2.4.20, Compose, Media3 ExoPlayer 1.11.1, Java-WebSocket 1.6.0, and ZXing 3.5.4. The phone uses Flutter/Dart and `mobile_scanner` 7.5.0. TV Gradle still emits legacy AGP Kotlin/DSL warnings.

## Pairing and network test method

For the first emulator run, a host test helper decoded the TV screenshot and pasted its short-lived payload into the phone's emulator input fallback. This established the control and media path. For the final QR decode check, the captured TV screenshot was copied to the phone app's `code_cache/koke-tv-qr.png`; the phone's **Scan emulator capture** action used `MobileScannerController.analyzeImage` to decode the QR, displayed the TV confirmation, and paired. The scanner camera screen exists, but a live phone camera view of the TV emulator was not exercised. `tools/pair-emulators.ps1` reproduces the paste fallback; it takes emulator serials as parameters and does not persist the token.

The TV's **Test reconnect** tile closes the active WebSocket without deleting the in-memory session. The phone reopens the socket with its session key, sends a fresh media grant, and both apps increment their recovery counters. This tests the application resume path; it does not simulate a Wi-Fi outage or process death.

## Results

| Check | Result | Evidence / limitation |
| --- | --- | --- |
| TV displays a current pairing QR | PASS | TV pairing screen (historical screenshot excluded from public repository); host ZXing helper decoded it. |
| Phone decodes TV QR from emulator screenshot | PASS | Phone `mobile_scanner` image analysis reached TV confirmation and paired; paired phone (historical screenshot excluded from public repository). |
| Phone camera scans TV QR live | NOT TESTED | Emulator camera could not be aimed at the other emulator's display in this run. |
| Both apps show connected status | PASS | Phone (historical screenshot excluded from public repository) and TV (historical screenshot excluded from public repository); final image-scan pairing also passed. |
| Play command received and acknowledged | PASS | Phone snackbar reported `play acknowledged: true`; TV and phone showed playing. |
| Pause command received and acknowledged | PASS | Phone snackbar reported `pause acknowledged: true`; phone (historical screenshot excluded from public repository) and TV (historical screenshot excluded from public repository) showed paused at 5/30 seconds. |
| Phone serves original fixture and TV requests it | PASS | TV Media3 prepared the 30-second WAV; phone HTTP 200 counter reached 1 and host status showed running. |
| HTTP `200`, `HEAD`, `206`, `416`, lengths and range headers | PASS | Flutter host tests passed full `GET`, `HEAD`, bounded/suffix ranges, `Content-Length`, `Content-Range`, and `416`. On emulators, phone counter observed one `200` and two `206` requests after seeks. |
| TV Media3 plays fixture | PASS | Player changed to playing and position advanced. Audible speaker output was not independently measured. |
| Seek changes position and uses byte range | PASS | Seek command acknowledged; position jumped and HTTP `206` counter increased to 2 in the integration run. A later seek remained in Media3's buffer and did not make another network request. |
| Unauthenticated media request denied | PASS | Host-side `curl --head` through the ADB forward returned `403` while the phone host was running. |
| Invalid pairing request rejected | PASS | `dart tools/ws_probe.dart` received `pair.reject: invalid_or_expired_offer`. |
| Expired QR rejected by phone parser | PASS | Flutter unit test rejected expired and unsupported offers. Live server-side expiry check is listed separately below. |
| Server rejects an expired QR after two minutes | PASS | A previously captured offer was replayed after its two-minute lifetime; `dart tools/ws_probe.dart` received `pair.reject: invalid_or_expired_offer`. |
| Explicit disconnect stops hosting | PASS | Phone showed disconnected/host stopped; TV showed disconnected (historical screenshot excluded from public repository); host bridge then returned connection failure (`000`). |
| Controlled WebSocket loss and recovery | PASS | TV (historical screenshot excluded from public repository) and phone (historical screenshot excluded from public repository) returned to connected with recovery count 1; playback commands still worked after resume. |
| Real Wi-Fi interruption/reconnection | NOT TESTED | ADB bridge and emulators do not prove router behavior. |
| Physical phone, TV stick, iOS, or background host | NOT TESTED | No physical/iOS test was performed. |

## Security and limitations

The pairing nonce, session key, and media grant are random and held only in process memory. The TV caps WebSocket message size at 8 KiB and retains at most 128 command IDs for deduplication. HTTP requests with no current bearer grant return `403`, and disconnect stops the host. This is **authentication without confidentiality**: `ws://` and `http://` expose the QR token, session key, grant, commands, and media to a capable local-network observer. Device identity is not cryptographically verified. There is no TLS bootstrap, certificate pinning, persistent secure credential storage, command rate limit, multi-phone policy, or production grant renewal. A 15-minute grant can expire during a long song. The fixture uses a temporary file and can be regenerated. Android screen-lock/background hosting and iOS lifecycle behavior are not tested; no foreground service is present yet.

The screenshot QR includes a temporary nonce and should only be shared after it expires. ADB forwards expose services on the development host's loopback and must be recreated after emulator restarts. The physical Mi TV Stick model and decoder support remain unknown.

## Next gate

Before Phase 1, verify the live camera QR path, add a secure identity/TLS plan, test Android foreground hosting and phone lock, and run the same range/playback/reconnection matrix on the actual stick and phone. Measure iOS foreground/background behavior separately. The emulator result supports proceeding with that physical feasibility work; it does not satisfy the roadmap's physical Phase 1 exit gate.
