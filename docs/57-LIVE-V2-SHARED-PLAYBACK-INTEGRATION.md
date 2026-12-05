# Phase 8I.1 — live V2 shared queue and playback integration

**Status (2026-11-22): BLOCKED before production cutover.** V1 remains the live queue and playback authority. Production V2 queue and playback writes remain disabled. No app data, owner PIN, approval record, or APK was changed.

## Prerequisites observed

- The installed TV build has a configured TV YouTube API key (presence checked without reading or printing its value). The TV owner review screen reports **Video approved on TV** for `Ee7cb8alwy8`; its private eligibility registry was updated. This establishes that the latest approval operation passed the TV-local PIN gate and independent availability check. It does not establish why an earlier approval attempt failed; the current implementation returns the same generic failure for both checks and does not retain a sanitized HTTP error.
- One phone resumed its existing V2 membership over the certificate-pinned WSS connection. The phone displayed **joined**, one connected participant, queue revision 0, and idle V2 playback. This was one live emulator reconnection, not a two-phone synchronization or playback test.
- The one-way TV authority activation marker is absent; V1 remains authoritative. No TV-local production caller invokes the cutover operation. The TV currently lacks a verified owner-authorized cutover action that checks the V1 controller state immediately before switching.

## Blocking integration gaps

1. `TvSharedPlayback` uses its default no-op `TvPlaybackDriver` in production. No V2 request invokes the real IFrame player, and actual IFrame readiness, playback, error, position, and `ENDED` events are not fed into the V2 state machine. Enabling its command flag would acknowledge state changes without causing playback.
2. `TvSharedQueue.takeFirstForPlayback()` durably removes the selected entry **before** the playback state changes. `TvSharedPlayback` keeps the selected current song, playback ID, revision, position, and command history only in memory. A TV process death after dequeue loses the current song and cannot restore it from the queue. The dequeue/current-song handoff needs one durable transaction or an equivalent recovery journal before production writes are safe.
3. The phone V2 connection only receives snapshots. Search actions and remote controls still target the V1 phone-owned queue; there is no V2 mutation request/ack path, revision conflict handling, or V2 Play Now route. Turning on TV writes would not produce a usable shared phone interface.
4. V2 production queue/playback flags are false, and the authority latch has no production activation caller. A safe one-way cutover must be initiated on the TV by the owner, after checking that V1 playback is idle and the V1 controller is disconnected. V1 and V2 must never drive the same player together.

These are implementation blockers, not a reason to relax WSS, participant authentication, TV-only approval, or karaoke eligibility. The approved video cannot safely make the current V2 path live by itself. Per the Phase 8I.1 stop condition, no production write gate or authority marker was enabled.

## Minimum safe continuation

1. Make queue dequeue and current-playback checkpoint one recoverable TV-side operation; restore only still-eligible video IDs and preserve duplicate-command protection across TV restarts.
2. Bind the V2 playback driver and real IFrame events to the existing TV player on the UI thread; advance once on the active video's genuine `ENDED` event. Reject stale events after song changes.
3. Add V2 phone command/ack routing and TV snapshot projection for Add, Play Now, queue controls, and remote controls, while retaining V1 behavior until cutover.
4. Add a TV-local, PIN-gated cutover action with the existing readiness checks and an explicit idle/disconnected V1 precondition. Open production V2 write gates only after focused persistence, transition, authentication, and two-participant synchronization tests pass.

## Validation and changes

One live phone emulator reconnect to the TV's pinned WSS V2 session was observed; the phone showed one participant and idle revision-0 snapshots. Static inspection confirmed the disabled gates, no-op driver, memory-only playback state, early durable dequeue, and missing cutover caller. No V2 queue mutation, V2 IFrame playback, two-phone synchronization, audible V2 playback, source test, APK build, or installation was performed. Existing Phase 8I test results are historical and were not rerun.

Files changed in this follow-up: this report, `PROJECT_STATUS.md`, and `CHANGELOG.md` only. Application source and security configuration were unchanged.
