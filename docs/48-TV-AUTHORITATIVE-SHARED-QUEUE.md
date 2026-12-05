# Phase 8D — TV-authoritative shared queue

**Status (2026-11-21): safe foundation implemented; production V2 queue writes BLOCKED.** The TV owns a persistent metadata-only V2 queue state machine, but the installed app rejects writes because transport protection and an independent TV karaoke eligibility source are missing. V1 phone queue and playback authority remain unchanged until an explicit cutover.

The queue foundation shall store a session-scoped revision, ordered upcoming entries, and consumed command IDs/participant sequence high-water in one atomic snapshot. Each entry needs a random queue ID, independently eligible YouTube video reference and trusted display metadata, added-by participant ID/name, position and creation time. Add, remove, reorder and clear shall validate the caller and expected revision, apply serially, and persist before broadcasting. A failed persistence write must leave the prior state intact.

**Release gate:** V2 WebSocket currently uses plaintext `ws://`, and the TV lacks a trusted karaoke eligibility source. Until both are solved with reviewed, established mechanisms, production V2 queue mutations must remain rejected. Unit/socket tests may inject a trusted eligibility source and test-only write gate; this does not enable the installed app. The phone can cache read-only TV snapshots. No V1 queue data or approval history is deleted.

## Implemented foundation

`TvSharedQueue` stores up to 30 ordered upcoming entries, a monotonic queue revision, per-participant sequence high-water and consumed command IDs. Each entry has a TV-assigned UUID, video ID, canonical title/artist/channel from the TV eligibility provider, added-by participant ID and derived display name, position in the snapshot, and creation timestamp. Client-supplied `approved` and title fields are ignored. The default production eligibility provider denies every ID.

Each `QUEUE_ADD`, `QUEUE_REMOVE`, `QUEUE_REORDER` or `QUEUE_CLEAR` is validated against its session, participant, command ID, sequence and expected revision. The queue state machine serializes mutations, rejects stale revisions and duplicate/stale commands, and writes one complete snapshot with Android `AtomicFile` before advancing memory. A storage failure leaves the previous revision and entries intact. The replay history is capped at 4,096 accepted command IDs; the queue rejects further mutations rather than silently forgetting replay records. Invalid or mismatched stored data is not deleted. A corrupted TV queue store prevents the read-only projection from loading and requires manual recovery before a future cutover.

The V2 hub reads that TV snapshot for `SESSION_SNAPSHOT`. When a test-injected write gate and trusted eligibility source permit a committed mutation, it sends a command acknowledgment and broadcasts the full `QUEUE_UPDATED` snapshot to every authenticated participant. In production `PairingServer` never enables that write gate, so `QUEUE_*` returns `shared_queue_security_and_eligibility_gate_closed`. The Flutter V2 client caches and displays the TV revision and upcoming entries read-only. No public queue controls or playback cutover were added. V1 phone SQLite queue, approvals, pairing and YouTube playback were not modified.

## Security decision required before enabling writes

1. **Transport:** V2 currently uses plaintext `ws://` with no pinned TV transport identity. The minimum next step is a reviewed authenticated encrypted channel, such as TLS with a TV identity pinned through the QR/code trust flow, and explicit migration handling for saved V2 credentials. The current application-layer join exchange alone does not protect later queue commands.
2. **Eligibility:** The TV has no reviewed-video projection or independently authorized YouTube Data API identity. It cannot trust a phone's `approved=true` flag or metadata as karaoke proof. Choose and approve a TV-held reviewed allowlist/projection or an independently checked source policy; define revocation, availability and update behavior. Until then the production provider denies all additions.

The test-only injected eligibility source recognizes three historically reviewed video IDs solely to exercise the queue algorithm. It is not bundled as a production allowlist. Both gates must be resolved and reviewed before a release build can accept V2 queue writes.

## Lean test results

| Required check | Actual result |
| --- | --- |
| Two participants add to one TV queue | **PASS in JVM socket test only**, with a test-injected trusted eligibility source and write gate. The installed app rejects writes. |
| Both participants receive the same queue | **PASS in JVM socket test**: both clients received identical `QUEUE_UPDATED` payloads after each accepted add. Phone UI cache was not live-tested with a nonempty TV queue. |
| Simultaneous additions | **PASS in queue unit test**: one add committed, the other received `stale_revision`; retry against the new revision preserved order. |
| Duplicate commands | **PASS** in queue unit and socket tests: repeated command ID/sequence did not add a second entry. Accepted command IDs and sequence high-water survived state-machine recreation. |
| Unauthorized mutation | **PASS in socket test**: an unauthenticated client received `JOIN_REJECTED`; the queue revision stayed unchanged. Wrong session/participant and unverified IDs were rejected in queue unit tests. |
| Queue survives TV process restart | **PARTIAL:** a new queue instance read the same persisted test backend and preserved entries, order, revision and replay state. An actual Android TV process restart with a nonempty queue was **NOT TESTED** because production writes remain disabled. |
| Remove, reorder, clear, failed storage write | **PASS in queue unit tests.** A failed write did not advance the in-memory revision. |
| TV tests and APK | **PASS:** 13 JVM tests, zero failures; `:app:testDebugUnitTest :app:assembleDebug` exited 0. |
| Phone analysis, affected test, APK | **PASS:** `flutter analyze --no-pub` had no issues; three `shared_session_test.dart` tests passed; the existing key-safe build script produced the mobile debug APK without printing the key. The full Flutter suite was intentionally not rerun. |
| Emulator installation and V1 regression | Both APKs installed with `adb install -r` successfully, preserving app data. The TV emulator then showed repeated launcher/System UI not-responding dialogs, so live V1 reconnect, queue and playback checks are **UNVERIFIED** on these APKs. No app data was cleared. |
| Physical TV / three phones | **NOT TESTED** in this lean milestone. |

No screenshot or audio claim is made. The emulator UI probe was interrupted by System UI instability; the JVM tests are not a substitute for a live multi-phone session.

## Files changed

Created: `tv_app/app/src/main/java/com/koke/tv/TvSharedQueue.kt`, `tv_app/app/src/test/java/com/koke/tv/TvSharedQueueTest.kt`, this report, and `docs/adr/ADR-017-atomic-tv-queue-foundation.md`.

Modified: `tv_app/app/src/main/java/com/koke/tv/V2SessionHub.kt`, `PairingServer.kt`; `tv_app/app/src/test/java/com/koke/tv/V2SessionHubSocketTest.kt`; `mobile_app/lib/feasibility/shared_session.dart`, `mobile_app/lib/main.dart`, `mobile_app/test/shared_session_test.dart`; `docs/04-DATABASE-DESIGN.md`, `docs/05-API-AND-COMMUNICATION.md`, `docs/adr/README.md`, `shared/PROTOCOL-DRAFT.md`, `PROJECT_STATUS.md`, and `CHANGELOG.md`.

## Next milestone

Phase 8E is next: shared remote and playback controls after transport identity, TV-side karaoke eligibility and explicit V1-to-V2 authority cutover are approved. Comprehensive three-phone and physical-device acceptance remains Phase 8F work.
