# Phase 8E — multi-device shared remote controls

**Status (2026-11-21): TV-owned V2 control foundation implemented; production shared controls BLOCKED.** V2 remains a separate test-gated session. The existing V1 phone still owns live playback and the official YouTube IFrame player is unchanged. No V1-to-V2 cutover occurred.

## Implemented foundation

`TvSharedPlayback` serializes Play, Pause, signed relative Seek, Replay, Next and Stop. It has a playback revision distinct from the Phase 8D queue revision, a TV-assigned playback ID, current song, requested or measured state, position and duration. An accepted command advances the playback revision; duplicate IDs/sequences and stale revisions or playback IDs are rejected. Next dequeues at most one TV-eligible queue entry, and two Next requests against one revision cannot consume two entries. Stop keeps upcoming songs. TV observation callbacks can replace request states with measured player states, but **no production IFrame callback is wired to V2 yet**.

The V2 hub authenticates the participant before dispatch. With a test-only injected driver and write gate, it acknowledges an accepted command and broadcasts one `PLAYBACK_STATE` snapshot to all authenticated participants. If playback consumes an upcoming entry, it also broadcasts `QUEUE_UPDATED`. `SESSION_SNAPSHOT` includes the TV's current song, playback ID, state, position, duration, playback revision and upcoming queue; a reconnecting phone receives this authoritative in-memory snapshot. The Flutter V2 client caches and displays these fields read-only. No shared remote buttons were exposed because production commands remain disabled.

The installed `PairingServer` constructs the V2 state model but never enables its playback-write gate. Production `PLAY`, `PAUSE`, `SEEK`, `REPLAY`, `NEXT` and `STOP` requests return `shared_playback_security_and_eligibility_gate_closed`. `PLAY_NOW` and `RESUME` remain disabled. V1 pairing, phone queue, playback commands and YouTube player code were not changed.

## Security blockers and minimum decisions

1. V2 still uses plaintext `ws://` without an authenticated encrypted TV transport identity. Before enabling commands, choose and review an established secure transport, such as TLS with a TV identity pinned through the QR/code trust flow; migrate saved V2 joins safely. The Phase 8C join proof alone does not protect later commands.
2. The TV has no independently trusted karaoke eligibility source. A phone's `approved=true` flag or arbitrary YouTube ID cannot authorize playback. Choose a TV-held reviewed-video projection with revocation/update rules, or a separately authorized TV validation path. Metadata alone is not proof of genuine karaoke.
3. Approve an explicit V1-to-V2 queue/playback authority cutover. Until then both modes must not control the same active player. The test driver is deliberately not connected to the live IFrame player.

No custom cryptography, transport bypass or phone-provided approval was added in this milestone.

## Lean test evidence

| Check | Result |
| --- | --- |
| Authorized participant controls playback | **PASS in JVM test-gated socket/state-machine tests.** Play, Pause, forward/backward Seek, Replay and Stop produced the expected TV model and driver actions. No live IFrame action was executed through V2. |
| Unauthorized participant | **PASS in JVM socket test:** an unauthenticated PAUSE received `JOIN_REJECTED`. |
| Duplicate command | **PASS in JVM tests:** repeat command ID/sequence was rejected and did not dispatch again. |
| Simultaneous Next | **PASS in JVM tests:** one of two same-revision requests advanced; the other received a stale-revision rejection. One upcoming entry remained. |
| Same snapshot for participants | **PASS in JVM socket test:** two clients received identical `PLAYBACK_STATE` payloads after Play and TV observation. |
| Reconnect restores state | **PASS in JVM socket test within one TV process:** a replacement client authenticated and received current song, playback revision and upcoming queue. TV process-death restoration was **NOT TESTED** and is not implemented for current playback state. |
| TV tests/build | **PASS:** 17 TV JVM tests, zero failures; `:app:testDebugUnitTest :app:assembleDebug` completed. |
| Flutter analysis/affected tests | **PASS:** analyzer reported no issues; four focused shared-session tests passed. No full Flutter suite was run. |
| Mobile debug build | **PASS:** the existing key-safe script produced the changed Flutter debug APK without printing the API key. |
| Emulator/physical audio and video | **NOT TESTED** for V2. An accepted command or a test driver call is not evidence of audible YouTube playback. Phase 8F remains the comprehensive multi-device acceptance milestone. |

## Files changed

Created: `tv_app/app/src/main/java/com/koke/tv/TvSharedPlayback.kt`, `tv_app/app/src/test/java/com/koke/tv/TvSharedPlaybackTest.kt`, this report, and `docs/adr/ADR-018-test-gated-v2-playback-revisions.md`.

Modified: `tv_app/app/src/main/java/com/koke/tv/TvSharedQueue.kt`, `V2SessionHub.kt`, `PairingServer.kt`; `tv_app/app/src/test/java/com/koke/tv/V2SessionHubSocketTest.kt`; `mobile_app/lib/feasibility/shared_session.dart`, `mobile_app/lib/main.dart`, `mobile_app/test/shared_session_test.dart`; `docs/05-API-AND-COMMUNICATION.md`, `docs/adr/README.md`, `shared/PROTOCOL-DRAFT.md`, `PROJECT_STATUS.md`, `CHANGELOG.md`.

## Remaining limits

The V2 current-song state and command history are in memory. A TV process restart after a queue dequeue can lose the current song while leaving its entry removed from the persistent queue. Queue/current checkpoint atomicity, actual IFrame integration, measured callback wiring and physical audio validation must be addressed before enabling shared controls. The Android TV emulator had System UI/launcher ANRs after the Phase 8D installation; no repeated emulator session was attempted here.
