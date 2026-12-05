# Phase 8J.1 — V2 emulator WSS connection reliability

**Status (2026-11-22): bridge and pinned WSS probe passed; two-phone shared-session acceptance remains open.** No application data, owner PIN, TV identity, participant registry, queue file or V1/V2 authority marker was cleared or reset.

## Diagnosis

`adb devices -l` and Android TV feature checks identified `emulator-5558` as the Google Android TV emulator and `emulator-5554` / `emulator-5556` as phone emulators. The TV app listens on TCP 8766. Its secure QR advertises `wss://10.0.2.2:18766`. `tools/emulator-bridge.ps1` previously configured only 18765→8765 and 19000→9000; the missing 18766→8766 mapping explains the original refusal or timeout when `adb forward --list` was empty. A manually added V2 rule happened to be present at the start of this pass, but it would be lost when ADB forwarding resets.

The phone parses the WSS endpoint directly from a fresh QR, stores that endpoint alongside its encrypted credential and certificate pin, and reuses the stored endpoint on resume. No code creates a dynamic V2 destination port. The earlier `10.0.2.2:50824` error could not be tied to a saved V2 endpoint, a QR payload, or a retained log entry; its exact origin remains **unproven**. The currently decoded TV QR advertised 18766. Dart `SocketException.port` can describe either socket endpoint, so the number alone cannot establish that the phone attempted to use 50824 as its WSS destination. No mobile endpoint code was changed on that unsupported assumption.

After restoring the bridge, restarting Phone 1 caused an actual TCP connection to the TV WSS listener, but the TV returned `invalid_credentials` and the phone entered `rejected`/`not joined`. Phone 2 likewise showed `invalid_credentials` for its V2 state, while its separate V1 phone-TV connection remained connected. This is an authentication result, distinct from a missing forward. The current evidence cannot distinguish an expired/rotated shared session from a lost/replaced TV member record or a mismatched saved participant credential. The existing client treats invalid credentials as terminal and requires a fresh QR+shared-PIN join; it does not fall back to plaintext or weaken the TV check.

## Permanent bridge and WSS startup changes

- The bridge script now validates connected emulator identities and TV features, checks all requested host ports before changing any mapping, uses `adb forward --no-rebind`, verifies ownership of V1 18765, V2 18766 and phone HTTP 19000, and reports each rule. A second invocation is idempotent. A conflicting phone HTTP mapping is rejected before any rule changes.
- TV WSS startup now logs a bounded exception class if its Keystore TLS identity, listener startup or listener callback fails. `secureV2Ready` is cleared on failure; the TV already withholds a usable V2 invitation unless this readiness flag is true and the owner-opened session exists. QR certificate pinning, WSS-only V2, owner PIN and participant authentication remain unchanged.
- A QR decoder now finds the V2 QR across emulator layouts. The probe helper reads a fresh screenshot into a temporary directory, checks the exact emulator WSS endpoint and expiration, performs a pinned TLS WebSocket upgrade through the selected TV forward, and deletes the temporary screenshot. It prints no QR JSON, token, shared PIN, certificate pin or credential.

## Focused results so far

| Check | Result |
| --- | --- |
| TV and two phone emulator identities | PASS — `emulator-5558` advertises Leanback/television; 5554 and 5556 do not |
| TV TCP 8766 listener | PASS — Android `ss` showed the listener |
| 18766→TV 8766 mapping and V1/HTTP mappings | PASS — bridge verified all three |
| Repeated bridge run | PASS — no changes or duplicate forwards |
| Conflicting 19000 mapping | PASS — rejected before modifying forwards |
| Fresh QR endpoint and validity | PASS — decoded privately; endpoint was `wss://10.0.2.2:18766` |
| Actual QR certificate SHA-256 pin, TLS and WSS upgrade | PASS — bounded Dart probe over 127.0.0.1:18766 with exact QR pin; no credentials sent |
| Phone 1 saved V2 credential resume | FAIL — TV returned `invalid_credentials`; no participant registered |
| Phone 2 saved V2 credential resume | FAIL — V2 UI showed `invalid_credentials`; its V1 connection remained available |
| Focused Flutter V2 tests | PASS — 13 tests |
| Focused TV V2 socket tests | PASS — 3 tests |
| Key-safe flagged TV debug build | PASS — `tools/build-tv-with-youtube.ps1 -EnableV2TestWrites` |
| New TV APK installed and post-install WSS startup | PENDING |
| Two fresh owner-authorized V2 joins, snapshots, commands, reconnect | BLOCKED pending the owner entering the current shared PIN on the phones; not inferred from transport probe |

## Data-preserving TV APK installation procedure

The TV source changed only to surface WSS startup errors, and its flagged debug APK built successfully. After confirming `adb devices -l` still identifies `emulator-5558` as TV, use **once**:

```powershell
adb -s emulator-5558 install -r .\tv_app\app\build\outputs\apk\debug\app-debug.apk
adb -s emulator-5558 shell am start -n com.koke.tv/.MainActivity
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\emulator-bridge.ps1 -TvSerial emulator-5558 -PhoneSerial emulator-5554
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\probe-v2-emulator-wss.ps1 -TvSerial emulator-5558
```

The `-r` install preserves app data; no uninstall or data-clear is used. The probe needs an owner-opened shared session displaying a fresh QR. The script requires the existing Gradle ZXing cache and Dart/mobile package configuration. For the second phone's V1 HTTP bridge, use a separate host port or switch the 19000 mapping intentionally after checking its owner; both phones use the same 18766 TV WSS forward.

## Remaining acceptance procedure

With a fresh TV QR and an owner-opened shared session, each phone must use **Scan session QR** or **Paste session QR (emulator)**, then the owner enters the displayed six-digit shared PIN privately. Verify two participants on TV, each phone's joined state and identical authoritative V2 snapshots. Exercise an approved video through queue/control commands from both phones, then temporarily disconnect and reconnect each phone. Do not reuse an expired invitation or send the PIN/QR JSON to logs or the report. These steps are not yet marked passed.

## Exact files changed

- `tools/emulator-bridge.ps1` — V2 forward, identity/conflict checks, idempotence and verification.
- `tools/DecodeQr.java` — find the V2 QR across emulator layouts.
- `tools/probe-v2-emulator-wss.ps1` and `mobile_app/tool/probe_v2_wss.dart` — private fresh-QR pinned WSS probe.
- `tv_app/app/src/main/java/com/koke/tv/V2SecureServer.kt` and `PairingServer.kt` — bounded WSS startup/connection diagnostics and readiness failure handling.
- This report, `PROJECT_STATUS.md`, and `CHANGELOG.md`.

The probe is a development-only diagnostic. It does not authenticate a participant or prove playback. Production V2 writes and the persistent V1-to-V2 cutover remain disabled.
