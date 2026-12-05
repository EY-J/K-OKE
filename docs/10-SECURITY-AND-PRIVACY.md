# 10 — Security and privacy

**Status:** Threat model and production controls remain proposed. Phase 0.5C implements short-lived one-use QR pairing, process-memory session credentials, a 15-minute bearer media grant, required authorization on media requests, bounded WebSocket messages, and explicit host shutdown on disconnect. Invalid and expired QR requests and unauthenticated HTTP requests were rejected on emulators. See [test evidence](20-EMULATOR-INTEGRATION-FEASIBILITY.md).

The prototype uses plaintext `ws://` and `http://`, so a local-network observer can read or replay credentials, commands, and media. The TV identity is not cryptographically verified; there is no TLS bootstrap, secure persistent key storage, command rate limit, production grant renewal, or Android foreground service. These limits must be resolved and tested before calling the transport secure or suitable for a shared network.

[ADR-009](adr/ADR-009-phone-library-tv-playback.md) plans to serve authorized phone-private song files, so its [Phase 2A security gate](27-PHONE-LIBRARY-TV-PLAYBACK-PLAN.md#storage-cache-and-security) must resolve scoped per-asset/session grants, revocation and transport/identity before production file hosting. This is planned, not implemented.

## Assets and threats

Protect imported media, rights notes, pairing credentials, queue control, and local device identity from other devices on the same Wi-Fi. Threats include a forged QR, passive LAN observation, replayed control commands, guessed media URLs, path traversal, stale grants, and accidental exposure through logs. A trusted home LAN is still shared with guests and other devices.

## Proposed controls

- Pair with a short-lived QR nonce and user confirmation of TV identity; bind credentials to a device/session and allow revocation.
- Use short-lived scoped media grants, opaque asset IDs, and strict path resolution. Restrict a grant to the paired TV, asset, and session where feasible.
- Authenticate WebSocket commands, cap message size/rate, deduplicate IDs, and reject invalid revisions.
- Decide and test LAN transport encryption during Phase 1. Plain HTTP/WebSocket would expose media and commands to LAN observers; if used for prototype only, label the risk and never imply confidentiality.
- Store secrets in platform secure storage, exclude them from backups/logs where appropriate, and clear tokens/cache on unpair. Do not log full media URLs or file paths.
- Ask only for required media and local-network permissions with clear purpose text. Keep the baseline local; no account, analytics, or cloud sync is assumed.

Security details are not frozen: certificate bootstrap, identity persistence, credential rotation, and iOS/Android network permission flows need a prototype and review. Avoid claiming encryption before it exists. See [communication](05-API-AND-COMMUNICATION.md).
