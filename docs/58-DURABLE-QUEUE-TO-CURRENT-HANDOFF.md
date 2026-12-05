# Phase 8I.2 — durable queue-to-current handoff

**Status (2026-11-22): persistence foundation implemented and focused JVM-tested.** Production V2 queue/playback writes and the one-way V1-to-V2 cutover remain disabled. The real YouTube player is not connected to V2.

## Stored state and atomic handoff

`TvSharedQueue` now stores the upcoming queue and a `TvPlaybackRecord` in the **same session-scoped `AtomicFile` snapshot** (schema 2). The record contains the current queue entry, its approved video ID and metadata, playback ID, status, position, duration, and playback revision. Queue revision and playback command high-water/ID history share that snapshot. Schema 1 queue files are read without deleting their entries; the next successful write migrates them to schema 2. The file still checks its embedded session ID, and production filenames remain session-scoped.

`PLAY`, `NEXT`, and a matching `ENDED` event select an eligible upcoming entry and commit **one file write** that both removes it from upcoming and makes it current. Driver dispatch occurs only after the commit. If the write fails, the in-memory playback fields roll back, the selected song remains in upcoming, the command is not acknowledged as accepted, and the same command can be retried. Accepted playback commands also persist their revision and replay protection in that write. A command against a stale playback revision or an old playback ID cannot consume another entry. A repeated completion event for the old playback ID is ignored. A current video's ID cannot be added again to upcoming.

Measured position, duration, and player status use the same stored snapshot. On TV playback-state recreation, a retained current entry keeps its playback ID and revisions but becomes **interrupted**, not playing; no queue advancement or player dispatch occurs from recovery alone. An old completion callback is ignored while interrupted. A future player bridge must explicitly reload/resume this entry and report measured player events. The existing TV eligibility source still gates a recovered or newly selected ID.

## Focused validation

| Check | Result |
| --- | --- |
| One-write handoff persists current plus queue removal and revisions | PASS — JVM memory-persistence test |
| Recreated queue/playback restore ID, metadata, position, duration, revision and ordered upcoming | PASS — JVM memory-persistence test |
| Simultaneous Next at one revision, duplicate command after restart, stale target/revision | PASS — focused playback tests |
| Duplicate completion event, including after reconstruction | PASS — JVM test; real IFrame callback remains unconnected |
| Failed write leaves selected entry available; same command retries | PASS — injected storage failure test |
| Session ID mismatch cannot restore another session; schema 1 queue migration | PASS — focused queue tests |
| Eligibility revocation still blocks a selected or upcoming video | PASS — focused registry tests |
| Actual Android `AtomicFile` process-kill/restart and V2 IFrame playback | NOT TESTED — no APK installation or live V2 write path |

The first focused run exposed two issues: a test expected revision 1 after three seed writes, and the no-eligible path stopped clearing revoked upcoming entries. Both were corrected. The final run of `TvSharedQueueTest` (6), `TvSharedPlaybackTest` (7), and `TvKaraokeRegistryTest` (8) passed: **21 tests, zero failures**. The final TV `:app:assembleDebug` passed through `tools/build-tv-with-youtube.ps1`, which supplied the existing ignored TV key without displaying it. The APK was **not installed**. No Flutter or full TV suite ran.

## Exact files changed

- `tv_app/app/src/main/java/com/koke/tv/TvSharedQueue.kt` — schema 2 aggregate, atomic handoff, persisted revisions/history and observation.
- `tv_app/app/src/main/java/com/koke/tv/TvSharedPlayback.kt` — commit-before-driver transitions, interruption recovery and duplicate completion handling.
- `tv_app/app/src/test/java/com/koke/tv/TvSharedQueueTest.kt` — schema 1 migration test.
- `tv_app/app/src/test/java/com/koke/tv/TvSharedPlaybackTest.kt` — handoff, restart, failed-write, duplicate completion and session-isolation tests.
- This report, `PROJECT_STATUS.md`, and `CHANGELOG.md`.

## Remaining limits

The tests used an injected memory file to simulate atomic writes and recreation; an Android process-kill check with a nonempty TV queue is still needed before production cutover. V2 playback still uses a no-op driver, phone V2 controls remain read-only, and V2 writes remain disabled. The next milestone is the real TV player bridge and its measured-event synchronization, followed by a separate owner-authorized cutover only after live recovery checks.
