# Phase 8J.12 — open karaoke playback and queue handoff

Date: 2026-11-23. Status: implemented and locally tested; live TV playback unverified.

## Findings and implementation

The existing TV `TvSharedQueue.commitPlayback` already performs one atomic queue-to-current file write, assigns/retains a unique playback ID through `TvSharedPlayback`, increments queue and playback revisions, and dispatches the IFrame driver only after commit. The principal direct-search blocker was the mandatory TV review-registry lookup in `QUEUE_ADD`: a filtered live result without an approved record returned `video_not_eligible_on_tv` and never reached the shared queue. The phone also displayed the old approval requirement.

Phase 8J.12 adds an open V2 queue policy. A phone submits the searched video ID, title and channel. The TV validates ID shape, metadata bounds, karaoke-related terms, obvious ordinary-video title exclusions, queue capacity, revisions and authenticated command identity. It retains a TV-local revocation check. The admitted metadata persists in the existing TV queue file, so a TV restart can recover current/upcoming without a manual review record. Review remains optional. The phone's search filtering and official IFrame player remain unchanged. No V1 route, credential, API key or approval history was removed. A later queue improvement permits repeated video IDs as separate queue entries with unique queue-entry IDs.

The reported “first revision check passed, then stale_playback_revision” has a separate possible source: `TvSharedQueue.commitPlayback` compares the durable playback revision and next revision after the state-machine check. The prior correlated logs did not include those stored values, so the exact live second-check mismatch is **not established**. A debug `storage_revision_validation` event now records expected, stored and next values on that rejection. The revision guard remains enforced. The new policy does not claim to resolve an independently reproduced storage-revision mismatch.

## Validation

| Check | Result |
| --- | --- |
| TV JVM suite | PASS — 57 tests, 0 failures |
| Open unreviewed karaoke enqueue, atomic first handoff, one-time removal, restart, Next | PASS — focused JVM cases |
| Non-karaoke metadata and revoked video rejection | PASS — focused JVM case |
| Flutter analysis | PASS — no issues |
| Focused V2 Flutter tests | PASS — 16 tests |
| Key-safe flagged TV debug build | PASS |
| Key-safe mobile debug build | PASS |
| Live search → shared queue → IFrame picture/audio on both phones and TV | NOT TESTED — APKs not installed |

APK paths: `tv_app/app/build/outputs/apk/debug/app-debug.apk` and `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`. Build configuration and API keys were not printed or modified.

## Changed files

- `tv_app/app/src/main/java/com/koke/tv/TvSharedQueue.kt` — open karaoke metadata validation, persisted eligibility and storage-revision diagnostics.
- `tv_app/app/src/main/java/com/koke/tv/PairingServer.kt` — select open queue policy for V2 sessions, retaining registry revocation.
- `tv_app/app/src/test/java/com/koke/tv/TvSharedQueueTest.kt` — unreviewed queue/playback and exclusion tests.
- `mobile_app/lib/feasibility/shared_session.dart` — send bounded result metadata with `QUEUE_ADD`.
- `mobile_app/lib/main.dart` — pass search-result metadata and explain direct queueing and YouTube restrictions.
- `mobile_app/test/shared_session_test.dart` — result-metadata validation and serialization coverage.
- `docs/adr/ADR-024-open-karaoke-shared-playback.md`, `docs/adr/README.md`, `PROJECT_STATUS.md`, `CHANGELOG.md`, and this report.
- `docs/adr/ADR-011-karaoke-only-catalog.md`, `docs/adr/ADR-017-atomic-tv-queue-foundation.md`, and `docs/adr/ADR-020-tv-owned-karaoke-review-registry.md` — supersession notes; `README.md` — current behavior.

## Remaining limits

Karaoke-like metadata is a screening heuristic, not content proof; authenticated clients can supply misleading metadata. YouTube can deny embedding or fail to load after queue admission. Actual picture and audible sound on the current emulator APKs are unverified. Production V2 cutover and writes remain gated. The original live storage-level revision mismatch needs a fresh diagnostic trace if it recurs.
