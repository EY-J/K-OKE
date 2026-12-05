# ADR-014 — Persistent local pairing and bounded recovery

**Status:** Accepted for version 1 Phase 6 recovery (2026-11-20). [ADR-015](ADR-015-tv-coordinated-multi-device-session.md) partly supersedes its single shared TV/phone credential and phone-owned snapshot model for future version 2 shared sessions. The existing version 1 implementation remains operational until explicit cutover. Extends [ADR-005](ADR-005-http-websocket.md) and [ADR-013](ADR-013-search-only-remote.md); neither the search-only interface nor official YouTube IFrame playback changes.

**Phase 8J.14 supersession:** [ADR-025](ADR-025-v2-only-session-and-v1-retirement.md) retires the V1 credential and reconnect path. Individual V2 credentials and pinned-WSS recovery are current.

## Context

The current QR offer is short-lived and one-use, and the authenticated WebSocket session resumes after a temporary socket loss. Both apps keep the session credentials only in process memory, so a phone or TV process restart requires another QR scan. The phone already persists its current/upcoming queue in SQLite and sends an authenticated revisioned snapshot on reconnect.

## Decision

- Keep the initial explicit QR confirmation and protocol version 1. Issue a random session ID and key with a fixed 30-day expiry. The TV rejects expired credentials and clears them on explicit unpair; the phone deletes its own saved copy when it unpairs or receives `invalid_session`.
- Store the phone's endpoint, TV identity, session ID, key, and expiry together through Android Keystore backed AES-GCM or iOS Keychain. Store the TV identity and session secret through Android Keystore backed AES-GCM. The encrypted Android files live in app-specific no-backup storage. Pairing secrets never enter SQLite, unencrypted preferences, source code, logs, or backup.
- On launch, the phone reads its stored credential and resumes the existing authenticated WebSocket session. The TV restores its credential before opening the pairing server. Existing session snapshots reconcile current/upcoming playback. An unchanged TV playback ID is never reloaded.
- Retry temporary connection failures with bounded exponential backoff and a user-visible manual retry path. A full phone process restart starts a new bounded retry cycle. Explicit Unpair sends a revocation request, waits briefly for the TV's `session.revoked` acknowledgment when reachable, and removes the phone credential locally.
- Keep phone queue authority and playback-ID guarded commands. An expired or revoked credential cannot control the TV. A fresh QR exchange is required after expiry/revocation.

## Limits

The prototype still uses a plaintext local WebSocket and the original QR-derived pairing exchange. Encrypted storage protects credentials at rest; it does not provide LAN transport confidentiality or cryptographic TV identity attestation. Production release requires a separate transport-security decision and physical-device validation. If the phone unpairs while offline, the TV cannot receive revocation until it is reachable; its credential expires at the fixed deadline or may be reset locally on TV.
