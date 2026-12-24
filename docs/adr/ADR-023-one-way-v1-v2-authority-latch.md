# ADR-023 — one-way V1 to V2 session authority

**Status:** Accepted as a gated Phase 8I migration design (2026-11-21). Production cutover is not activated. Refines [ADR-015](ADR-015-tv-coordinated-multi-device-session.md), [ADR-017](ADR-017-atomic-tv-queue-foundation.md), and [ADR-018](ADR-018-test-gated-v2-playback-revisions.md). V1 remains the live authority until an explicit, verified cutover.

**Phase 8J.14 current use:** [ADR-025](ADR-025-v2-only-session-and-v1-retirement.md) retires the V1 listener and adds TV-local owner activation of this same persistent latch. Its fail-closed storage and prerequisites remain. Final live cutover verification is pending installation.

## Context

V1 lets one phone own the queue and send playback commands. V2 has individually authenticated participants, a TV queue foundation, and a TV playback state machine, but its production mutation gates remain closed. Allowing both protocol versions to mutate one active playback session would create competing authorities. A failed migration must not silently reactivate V1.

## Decision

- Store a one-way V2 authority marker in a TV-private Android `AtomicFile`, authenticated and encrypted with an Android Keystore AES-GCM key. A valid marker means V2 authority; no marker and no Keystore activation key means V1. A corrupt marker, lost marker with surviving key, or unreadable Keystore state blocks both mutation paths.
- A future **TV-local owner action** may activate V2 only after pinned WSS, a TV-specific API key, independently TV-approved karaoke content, and V1 controller disconnection have been verified. No participant message can invoke activation. Phase 8I has no production activation caller.
- Guard V1 media, YouTube load, playback and phone snapshot mutations at the TV server. Guard V2 queue and playback commands independently of their existing production-disabled feature flags. A rejected V1 command gets an acknowledgment; pairing and heartbeat remain available during migration.
- Scope TV queue snapshots to the V2 session ID. Preserve older queue files and the phone's V1 SQLite data. New owner-opened sessions receive a separate queue foundation.
- Do not enable V2 queue/playback writes until TV IFrame control, natural completion, durable current playback, phone command routing and live eligibility checks are integrated and verified.

## Consequences

The latch and closed gates prevent a premature split authority. V1 continues to work while the prerequisites are missing. Once activation is eventually authorized and persisted, rollback requires an explicit data-aware migration procedure; deleting one file or restarting the TV is not a downgrade path. A missing or corrupt authority marker with an existing Keystore key blocks writes and requires owner-directed recovery. The current V2 playback state machine does not drive the IFrame player, so the latch alone does not complete cutover.

## Validation

Three focused JVM authority tests and a socket test for the additional V2 gate passed with the selected queue, playback, joining and hub tests. TV debug build passed. No APK was installed and no production cutover was attempted. See [Phase 8I report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/56-V1-TO-V2-AUTHORITY-MIGRATION.md).
