# Phase 8F — secure V2 WebSocket transport

**Status (2026-11-21): QR-pinned WSS implemented and locally handshake-tested. Phone-to-TV V2 QR join and physical TV remain unverified. Production V2 queue and playback writes remain closed.**

## Design

- V1 stays on `ws://<tv>:8765` with its existing authority. V2 uses a separate TLS WebSocket listener on port 8766. Protocol 2 frames sent to the V1 listener are rejected before the V2 authentication hub sees them.
- The TV generates a persistent P-256 EC key and self-signed X.509 certificate in Android Keystore. The private key is non-exportable. The TV QR contains a `wss://` endpoint and SHA-256 fingerprint of the full certificate DER. The phone accepts only an exact certificate pin, matching endpoint host/port, and a current certificate validity period. It saves the pin beside the participant credential in existing Keystore-encrypted storage and checks it again on reconnect. There is no CA fallback or plaintext retry.
- The TV limits V2 TLS to TLS 1.3 or forward-secret ECDHE_ECDSA authenticated cipher suites. An initial RSA identity could not complete a handshake on the Android emulators: Conscrypt attempted an RSA private operation unsupported by its signing-only Keystore key (`INCOMPATIBLE_PADDING_MODE`). The replacement EC identity completed the handshake. No V2 participant had joined the new TLS identity before that change. The unused RSA alias was not deleted.
- A changed certificate makes the phone stop V2 reconnect attempts and require a new secure QR scan. Existing plaintext V2 credentials remain in encrypted storage until replaced; they are never used to connect. No automatic key rotation occurs.
- Manual session-code joining is paused because the code and unauthenticated NSD discovery cannot bind the TV certificate. The TV displays only secure QR joining; the phone code-entry control is disabled. V2 production queue/playback mutations remain blocked by the independent TV-side karaoke eligibility and V1-to-V2 authority cutover gates.

## Evidence

| Check | Result | Evidence |
| --- | --- | --- |
| Correct TV emulator identity | PASS | `emulator-5556` has a 1920×1080 display; `emulator-5554` is the 1080×2400 phone. ADB forwarding was moved to the TV. |
| QR pin and WSS listener | PASS | The TV screen displayed the secure V2 QR; local port 18766 was forwarded to TV port 8766. The QR pin matched the TLS certificate. |
| Valid pinned TLS WebSocket | PASS | A local Dart `WebSocket.connect` probe with no trusted roots accepted the QR-pinned certificate and completed the WebSocket handshake. |
| Wrong certificate pin | PASS | The same probe rejected a different pin with `HandshakeException`. |
| Reconnection and persistent identity | PASS | The pin worked on a second connection and after force-stopping and reopening only the TV app. No data was cleared. |
| Plaintext V2 | PASS | A protocol-2 frame on the V1 plaintext listener received `secure_transport_required`/connection closure; no credential was sent. |
| Invalid/expired participant credentials | PASS in JVM tests | Existing targeted `V2SessionHubSocketTest` rejects unknown, expired and revoked credentials. This was not repeated on a live phone. |
| Real phone-app V2 QR join/resume | NOT TESTED | The final mobile APK was built but not installed; no real phone QR join was attempted in this lean pass. |
| Physical Android TV, iOS, multi-phone | NOT TESTED | Device-specific TLS and joining remain to be verified. |

TV debug build and targeted V2 JVM socket tests passed. Flutter analysis and five focused shared-session tests passed. The final mobile debug APK was built using the existing key-safe script. No full suites or playback/audio tests were run. A TV install on the actual TV emulator was necessary to resolve the Keystore TLS handshake issue. An earlier TV APK was mistakenly installed on the phone emulator; it was stopped, the phone app was relaunched, and its data was preserved. The extra TV package on the phone was not uninstalled because its prior installation state is unknown and uninstalling could delete data.

## Changed files

- TV: `TvTlsIdentity.kt` (persistent EC identity), `V2SecureServer.kt` (WSS listener and safe TLS suites), `PairingServer.kt` (separate V2 port and plaintext V2 rejection), `V2SessionHub.kt` (production code-join gate), `TvNsdAdvertiser.kt` (TLS port), `MainActivity.kt` (secure QR wording).
- Phone: `shared_session.dart` (QR pin parsing, exact pin verification, secure reconnect and legacy credential refusal), `TvNsdDiscovery.kt` (WSS discovery endpoint), `main.dart` (paused code join), `shared_session_test.dart` (pin and plaintext-invitation tests).
- Documentation: this report, `ADR-019-pinned-local-v2-tls.md`, `ADR-016-high-entropy-shared-session-invitations.md`, `docs/adr/README.md`, `docs/05-API-AND-COMMUNICATION.md`, `PROJECT_STATUS.md`, and `CHANGELOG.md`.

## Remaining limits and Phase 8G

The deployed mobile app must still scan a fresh secure QR, join over WSS, save its pin, and resume after a restart. Certificate mismatch and revoked credentials should then be checked with the real app. Manual code joining needs a separately reviewed certificate-binding channel. An explicit TV-local identity-reset/revocation flow and physical Android TV validation are also open. Phase 8G should address TV-side karaoke eligibility and the V1-to-V2 authority cutover while keeping shared writes closed until those gates pass.
