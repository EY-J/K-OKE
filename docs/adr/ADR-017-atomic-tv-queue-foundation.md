# ADR-017 — atomic TV queue foundation with closed write gates

**Phase 8J.12 update:** [ADR-024](ADR-024-open-karaoke-shared-playback.md) supersedes reviewed-video-only queue eligibility. Atomic persistence, authenticated mutations and the production write gate remain.

**Status:** Accepted for the Phase 8D foundation (2026-11-21). This refines [ADR-015](ADR-015-tv-coordinated-multi-device-session.md); V1 remains authoritative until an explicit cutover.

## Context

The TV has no Room or SQLite dependency. Phase 8C already uses Android `AtomicFile` for small local metadata. The planned V2 queue is capped at 30 upcoming entries. V2 transport is plaintext and no TV-held karaoke eligibility source exists. Enabling public writes now would allow unaudited IDs and expose queue control to transport attacks.

## Decision

- Store the TV queue and revision as one metadata-only atomic snapshot using Android `AtomicFile`; serialize mutations in one TV state machine. This replaces the proposed Room dependency for this limited foundation. The snapshot also retains per-participant sequence high-water and consumed command IDs for restart-safe replay rejection.
- Accept a V2 add only after a TV-owned eligibility provider supplies the canonical video ID and metadata. The production provider denies all additions until a trustworthy source is approved. Client `approved` flags and titles never grant eligibility.
- Keep the production V2 mutation gate closed until authenticated encrypted transport and the eligibility provider are implemented and reviewed. Test code may inject both gates to verify the queue algorithm, but no production path may enable it in Phase 8D.
- V1 retains its existing phone queue, SQLite data and playback semantics. The V2 queue is separate and cannot control the V1 player. An explicit later cutover is required before shared playback.

## Alternatives and consequences

Room/SQLite would be appropriate for a larger history or relational catalog, but adds a dependency and migration surface for one small snapshot. A plain JSON file without atomic replacement could lose the queue on interruption. A phone-provided approval flag would fail the TV-side trust requirement. The chosen snapshot rewrites at most 30 entries and bounded replay metadata per mutation; storage size and restart behavior must be checked on devices. Production shared writes and live multi-client synchronization remain blocked until the two security gates are closed.
