# Phase 8F.1 — emulator V2 QR joining

**Result (2026-11-21): PASS on the paired emulators.** The phone joined the TV as one V2 participant using the exact TV QR invitation and the existing pinned WSS path. No application source changed.

## Cause and method

The earlier manually reconstructed invitation produced `FormatException: Invalid or expired shared-session QR`. Its exact defective field is unknown because that reconstruction was not retained. A fresh QR was generated on the TV and decoded directly from one ADB screenshot with ZXing. The decoded payload had protocol version 2, type `session.invitation`, nonempty TV identity, 32-character session ID, 22-character invitation ID, `wss://10.0.2.2:18766` endpoint, a 32-byte invitation token, a 32-byte certificate SHA-256 pin, `bridge: true`, and a millisecond expiration about 119 seconds after capture. The TV and phone emulator clocks differed by about one second. These fields satisfy the existing phone parser.

The exact decoded JSON was entered into **Paste session QR (emulator)** without printing or manually rebuilding its token or certificate pin. Android's `input text` initially entered only a 375-character prefix of the 387-character payload; the remaining suffix was entered and the phone field was checked for exact equality before submitting. The phone accepted the invitation and completed the existing WSS join. The phone displayed `Status: joined · Connected phones: 1`; the TV displayed `Connected phones: 1` and `Connected: 1`. The TV's ADB forwarding remained `tcp:18766 → tcp:8766`. The QR token, full JSON and screenshot were not retained in the repository or report.

## Checks

| Check | Result |
| --- | --- |
| Fresh TV QR decoded without reconstructing fields | PASS |
| Field names, URL scheme, token/pin sizes, expiration units and clock alignment | PASS |
| Phone parsed the exact QR and connected over the existing certificate-pinned WSS implementation | PASS |
| TV registered one V2 participant; both screens showed count one | PASS |
| Focused Flutter `test/shared_session_test.dart` | PASS, 5 tests |
| Full suites, APK rebuilds, APK reinstalls | NOT RUN; no source changed |
| Physical TV, real camera scan and multi-phone joining | NOT TESTED |

## Files changed and limits

Documentation only: `docs/51-V2-EMULATOR-QR-JOIN-FIX.md`, `PROJECT_STATUS.md`, and `CHANGELOG.md`. No app source, APK or application data was changed. This pass verifies one emulator phone joining by exact QR paste; camera scanning, physical TV compatibility and broader multi-client behavior remain open. V1 ownership and production V2 queue/playback write gates remain unchanged. Phase 8G was not started.
