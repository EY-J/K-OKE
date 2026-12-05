# ADR-020 — TV-owned karaoke review registry with closed approval gate

**Phase 8J.12 update:** [ADR-024](ADR-024-open-karaoke-shared-playback.md) supersedes mandatory review for V2 playback. The TV-local registry, owner approval and revocation history remain for optional curation.

**Status:** Accepted for the Phase 8G foundation (2026-11-21); reviewer-gate implementation refined by [ADR-021](ADR-021-tv-local-owner-pin-review.md). Refines [ADR-017](ADR-017-atomic-tv-queue-foundation.md), [ADR-018](ADR-018-test-gated-v2-playback-revisions.md), and [ADR-019](ADR-019-pinned-local-v2-tls.md). This record describes Phase 8G; Phase 8H.1 added local reviewer authorization. Production V2 queue/playback writes remain closed.

## Context

V2 participants can join over pinned WSS but all have equal ordinary queue/playback permissions. That credential does not prove a participant is an editorial reviewer. Phone-side SQLite approval history and YouTube metadata cannot become TV approval merely by being sent over authenticated transport. The existing TV queue has a deny-all eligibility interface and uses Android `AtomicFile` for small metadata snapshots.

## Decision

- Keep a TV-private, metadata-only reviewed-video registry and append-only approval/revocation events. Persist the atomic snapshot under no-backup storage, encrypted and authenticated with an Android Keystore AES-GCM key. An unreadable store fails closed and is not silently replaced.
- Only a separate `TvReviewerAuthority` capability can authorize a review mutation. Production supplies no reviewer and no TV-owned availability verifier in Phase 8G; neither V2 participants nor V1 phone SQLite records have a route to approve or revoke. Test fixtures may inject those capabilities to prove the state machine.
- Approval requires an explicit human review record (backing and picture confirmation, reason, reviewer and timestamp) plus an independent public/embeddable check no older than 24 hours. Title/channel metadata and participant `approved` fields never grant approval. The registry resolves only approved, non-revoked records with a fresh recorded availability check.
- Queue insertion, dequeue for playback, and current-playback reconciliation query the TV registry. A revoked or expired entry is skipped before loading. Reconnecting clients receive a snapshot after current playback eligibility is reconciled. The existing V2 current-song state is memory-only; no process-restart playback restoration path is enabled yet.
- Retain V1 phone authority and keep production V2 queue/playback write gates closed until a trustworthy reviewer identity, independent availability checker, and explicit V1-to-V2 cutover are designed and verified.

## Consequences

The TV has an independent persisted eligibility source but no production-approved video yet. Existing phone approvals are not imported. A future secure reviewer setup must be established through a distinct capability, with a human review interface and an independent availability check. Approval freshness expires after 24 hours until rechecked. The registry survives TV process recreation in focused persistence tests; a real device process-restart test remains open. Physical TV and live V2 playback remain unverified.
