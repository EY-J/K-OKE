# ADR-015 — TV-coordinated multi-device session

**Status:** Accepted for the Phase 8B server foundation (2026-11-21). Phase 8C joining now follows [ADR-016](ADR-016-high-entropy-shared-session-invitations.md). The user approved a future TV-authoritative shared session with equal karaoke controls for participants. Phase 8B implements only a version 2 multi-client, authenticated, read-only server foundation; queue ownership and playback advancement remain with the version 1 phone until a later explicit cutover. This ADR supersedes the phone-owned queue/session portion of [ADR-009](ADR-009-phone-library-tv-playback.md) and [ADR-014](ADR-014-persistent-pairing-and-recovery.md) **for the future version 2 shared mode only**. Existing version 1 behavior remains accepted during migration. Phone search, SQLite review history, and official IFrame playback remain governed by [ADR-012](ADR-012-direct-filtered-youtube-search.md), [ADR-011](ADR-011-karaoke-only-catalog.md), and [ADR-010](ADR-010-official-youtube-iframe-tv.md).

**Phase 8J.14 supersession:** [ADR-025](ADR-025-v2-only-session-and-v1-retirement.md) completes the source-level V1 retirement. Its TV-owned multi-phone session decision remains in force; the historical coexistence boundary no longer describes the new runtime.

## Context

The current TV server has one active authenticated socket and one saved pairing secret. The phone writes the queue, handles natural song endings, and sends revisioned snapshots to the TV. Several phones would race to mutate that state, and one phone exiting could interrupt advancement. Phase 8A audited these paths in the [multi-device plan](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/45-MULTI-DEVICE-ARCHITECTURE-AND-PROTOCOL-PLAN.md).

## Decision

- One TV will coordinate one shared session. Each phone will have an independent participant identity and credential. Participants have equal song and playback controls; account/admin policy for exceptional actions remains a later decision.
- Use an explicitly versioned protocol 2 path. Version 1 retains its existing single-phone pairing, queue and playback semantics until the TV queue migration is ready. Version 1 and version 2 cannot each mutate the same session queue.
- Phase 8B adds multiple authenticated socket handling, participant presence broadcasts, a typed protocol envelope, heartbeat timeout, replay protection, and a read-only session snapshot. It does **not** issue production version 2 credentials, join by QR/code, mutate a shared queue, or control TV playback through version 2. Unauthenticated joins fail closed.
- Phase 8C must add individually issued credentials and secure QR/code joining. Phase 8D must add a durable TV queue, independent eligibility checks, and an explicit one-time authority cutover. Phase 8E will move remote controls and automatic advancement to the TV. The existing phone SQLite catalog and approval events are preserved.
- No raw YouTube ID is playable through version 2 merely because a participant is authenticated. The official IFrame player remains unchanged.

## Alternatives

Keeping one phone as leader would require leader election and split-brain recovery when it disconnects. A cloud coordinator conflicts with the free, local-session direction. Reusing protocol 1 message meanings for a TV-owned queue risks two authorities and stale-phone overwrites.

## Consequences and limits

The version 2 foundation is testable with injected, test-only credentials but cannot be joined by public phones until Phase 8C. Its in-memory command-result cache and participant sequence high-water protect one server lifetime; durable replay records and TV queue persistence are Phase 8D work. The current local WebSocket transport is plaintext and is not a production multi-user security solution. Production joining requires authenticated encrypted transport, invitation expiry, code rate limiting and credential storage/revocation. Three phone applications and ten-participant capacity are unverified. Phase 7.1 intermittent audio and the loading-timeout acceptance gap are unaffected.
