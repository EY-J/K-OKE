# ADR-018 — test-gated V2 playback revisions

**Status:** Accepted for the Phase 8E foundation (2026-11-21). This refines the future shared-control direction of [ADR-015](ADR-015-tv-coordinated-multi-device-session.md) and retains the closed production gates in [ADR-017](ADR-017-atomic-tv-queue-foundation.md).

## Context

Two authenticated phones can issue commands at the same moment. A toggle or a command without a playback target could advance or pause the wrong song. V2 still uses plaintext WebSocket transport, and the TV lacks an independently trusted karaoke eligibility source. Phase 8E must not cut over the working V1 player while those gates remain open.

## Decision

- Model V2 playback in a TV-owned state machine with a playback revision separate from the queue revision. Authenticated commands require a unique command ID, participant and session binding, sequence and expected playback revision. Current-song commands also require the exact TV playback ID.
- Use explicit Play and Pause; Seek carries a bounded signed millisecond delta, and Replay, Next and Stop have distinct effects. A successful Next changes the playback revision and ID, so another Next based on the old revision cannot skip a second song.
- TV player observations, rather than accepted requests, supply measured playing/paused/error state and position/duration. TV broadcasts snapshots to authenticated V2 participants. On reconnect, a phone requests the latest TV snapshot.
- The production V2 playback-write gate remains **closed**. Tests may inject a driver and eligible queue fixtures. No production V2 command may call the existing IFrame player until authenticated encrypted transport, TV-side eligibility and an explicit V1-to-V2 authority cutover are reviewed.

## Alternatives and consequences

Reusing the V1 phone-owned command path would create two playback authorities. A toggle makes simultaneous requests ambiguous. Directly trusting a phone's selected YouTube ID bypasses the karaoke gate. The chosen test-gated model verifies command ordering without altering V1. Its current playback state and command history are in memory; TV process-death recovery and atomic queue/current checkpointing remain open. Accepted test-driver commands do not prove actual video or audible backing.
