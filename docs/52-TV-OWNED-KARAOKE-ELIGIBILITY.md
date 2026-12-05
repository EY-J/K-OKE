# Phase 8G — TV-owned karaoke eligibility

**Status (2026-11-21): TV registry and enforcement foundation implemented; production approval and V2 queue/playback writes remain closed.** No videos were approved or imported from phone SQLite.

## Architecture and authority

The TV owns a private reviewed-video registry, independent of V2 participant metadata and phone search results. Each record contains the 11-character YouTube ID, canonical title/artist/channel, approval status, reviewer identity, review time, approval reason, availability-check time, and revocation time/reviewer/reason. Append-only approval and revocation events retain the decision history. The registry is a small metadata-only atomic file in no-backup storage, protected with Android Keystore AES-GCM. Unreadable or unauthenticated storage fails closed without erasing the file.

The current V2 join credential grants ordinary participant access only; it does not establish a reviewer. Production therefore injects **no reviewer authority** and **no independent availability verifier**. There is no V2 approval/revocation command, phone approval import, debug bypass or automatic metadata approval. A test-only capability injection exercises approval and revocation rules. Human review requires confirmed backing and picture plus a reason; a separate TV-owned public/embeddable check must be fresh. A title containing “karaoke,” a client `approved=true` flag, or a phone SQLite approval record is insufficient. This is the blocker to approving real videos on TV.

The production queue now uses the TV registry resolver instead of its old deny-all placeholder. Queue Add looks up the ID and uses canonical TV metadata. Dequeue for playback rechecks eligibility and atomically skips entries whose approval was revoked or whose recorded availability check aged past 24 hours. The V2 playback state checks current eligibility before commands and snapshots, stops a newly revoked current selection in its test driver, and rejects old playback observations. A new connection's session snapshot therefore cannot authorize restoration of an ineligible current video. V2 has no process-restart current-song restoration path yet; no production IFrame driver is wired.

V1 retains its existing phone queue, approved-song history, search and IFrame playback. Both production V2 queue and playback write gates remain closed; no V1-to-V2 cutover occurred.

## Focused evidence

| Requirement | Result |
| --- | --- |
| Explicitly reviewed and availability-checked video accepted | PASS in JVM registry/queue tests with injected test reviewer and checker |
| Unapproved video rejected | PASS in JVM registry/queue tests |
| Revoked video rejected at Add and dequeue; current selection stopped on reconciliation | PASS in JVM tests |
| Regular participant cannot self-approve or revoke | PASS in JVM test; production has no reviewer capability or network approval route |
| Fabricated participant approval/title/reviewer metadata ignored | PASS in JVM queue test |
| Registry survives state-machine recreation | PASS in JVM memory-persistence test; Android app process restart NOT TESTED |
| Unreadable registry fails closed | PASS in JVM test |
| TV debug APK build | PASS, `assembleDebug` |
| Focused affected TV tests | PASS, 21 tests: 6 registry, 5 queue, 3 playback, 7 V2 socket |
| Mobile build/tests, emulator install, physical TV | NOT RUN; mobile source unchanged and live V2 writes remain disabled |

One initial focused run had a test expectation error: the test used the old queue revision after revoked entries had been purged. The test was corrected to read the committed revision, and the final focused run passed. No application data was cleared.

## Files changed

- Created: `tv_app/app/src/main/java/com/koke/tv/TvKaraokeRegistry.kt`, `tv_app/app/src/test/java/com/koke/tv/TvKaraokeRegistryTest.kt`, this report, and [ADR-020](adr/ADR-020-tv-owned-karaoke-review-registry.md).
- Modified: `tv_app/app/src/main/java/com/koke/tv/PairingServer.kt`, `TvSharedQueue.kt`, `TvSharedPlayback.kt`, `V2SessionHub.kt`; `docs/adr/README.md`, `docs/04-DATABASE-DESIGN.md`, `PROJECT_STATUS.md`, and `CHANGELOG.md`.

## Phase 8H

Establish a reviewer identity separate from ordinary V2 membership, a TV-owned or otherwise independently trustworthy availability/embeddability check, and a reviewed way to submit human evidence and revoke entries. Then test real Keystore persistence over an Android TV process restart and a secure transfer of selected historical phone approvals only after individual review. Keep V2 writes closed until these gates and the explicit V1-to-V2 authority cutover are validated.
