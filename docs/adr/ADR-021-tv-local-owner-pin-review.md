# ADR-021 — TV-local owner PIN for karaoke review

**Status:** Accepted for Phase 8H.1 (2026-11-21). Refines [ADR-020](ADR-020-tv-owned-karaoke-review-registry.md). Production V2 queue and playback writes remain disabled.

## Context

V2 participant credentials prove session membership, not content-review authority. The TV emulator does not advertise a secure Android lock screen or biometric feature. Phase 8H supplied TV-side availability screening but left the reviewer capability closed. The owner needs a local review method that can work with a D-pad remote while retaining review history and existing V1 behavior.

## Decision

- The first owner enrolls an 8–12 digit PIN **on the TV screen only**. Enrollment is possible only when no owner verifier or Keystore key exists. A missing or corrupt verifier with an existing key fails closed.
- Derive a 256-bit verifier with PBKDF2-HMAC-SHA256, a random 256-bit salt and 210,000 iterations. Store the verifier and failed-attempt state in an atomic AES-GCM encrypted file protected by a non-exportable Android Keystore key. No plaintext PIN is persisted or logged.
- Persist an attempt before comparing the PIN. After five failures, lock locally for five minutes; repeated lockouts increase to 15 minutes, one hour, then 24 hours. A persistence or clock-rollback failure denies authentication. A successful PIN resets the counters.
- A valid PIN grants a short-lived **synchronous, thread-local** reviewer capability for one local approval or revocation call. The reviewer ID is fixed as `tv-owner`. No WebSocket command, phone credential, QR invitation or participant-supplied reviewer field can invoke enrollment or review mutation.
- The owner checks the actual current TV video, explicitly confirms backing, picture and lyrics, then supplies the PIN. The TV registry independently rechecks YouTube availability before approval. Revocation also requires the PIN and appends an audit event.
- A forgotten PIN has no remote recovery or bypass. A deliberate owner-authorized application-data reset and fresh human review is the last-resort recovery; it erases local pairing and approval data. No reset occurs automatically.

## Alternatives considered

- Android device credential or biometric gating: unavailable on the tested TV emulator and not verified on the target stick.
- V2 participant as reviewer: rejected because any participant could approve their own submission.
- Plain PIN hash in application preferences: rejected because attempts and verifier would be easier to tamper with or inspect.

## Consequences and limits

The PIN is an app-local secret, not a hardware-backed proof of the owner's civil identity. Physical access to the TV during first enrollment is the trust bootstrap; the owner must enroll before sharing the device. Android Keystore availability and hardware backing on the physical Mi TV Stick are unverified. Lockout timing depends on Android's wall clock; a privileged actor able to advance it can shorten a lockout. TV emulator enrollment and app-restart persistence passed, while live API-key availability and physical TV checks remain open. The build key is separate from the mobile key, and production V2 shared writes remain closed until the planned cutover.
