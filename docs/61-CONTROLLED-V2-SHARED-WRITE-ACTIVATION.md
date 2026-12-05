# Phase 8I.5 — controlled V2 shared-write activation

**Status (2026-11-22): debug-only TV test gate implemented and built; live V2 operation not yet verified.** Production V2 writes and the persistent V1-to-V2 authority cutover remain disabled. No app data was cleared or APK installed in this phase.

## Existing read-only gate

`PairingServer` supplied neither `queueWritesEnabled` nor `playbackWritesEnabled` to `V2SessionHub`, so both defaulted to `false`. Its authority callback also required the persistent V2 authority latch, which has not been activated. The hub advertised `foundation_read_only`; the Phase 8I.4 phone correctly disabled shared controls in that mode.

## Development activation

The TV debug build can request the test gate with `-Pkoke.v2DebugSharedWrites=true`. `tools/build-tv-with-youtube.ps1 -EnableV2TestWrites` passes that property while reading the TV YouTube API key from the existing ignored `tv_app/.env.youtube-tv.txt` file. The script does not print the key. Without the switch, the flag is false. The release build type hardcodes `V2_TEST_WRITES_REQUESTED=false`, and the runtime gate also requires `BuildConfig.DEBUG`; a release APK cannot enable it through the Gradle property.

The runtime gate opens only when the TV still has V1 latch ownership, a TLS server identity, a TV eligibility registry and shared playback store, an enrolled or temporarily locked TV owner PIN, and a configured TV API key. If any prerequisite is absent, V2 stays read-only. The gate is fixed at TV process startup and cannot be changed by a phone message. It does **not** write the persistent authority latch or migrate V1 state.

When this flagged debug build opens the gate, the existing pinned-WSS V2 hub reports `tv_authoritative` in join, resume and session snapshots. It accepts the existing authenticated, revisioned queue and playback commands. The same process rejects V1 state mutations so V1 and V2 cannot independently control one active player. V1 pairing and heartbeat remain available, and ordinary unflagged builds keep the previous V1 behavior. Owner-only approval, revocation and session administration are unchanged. Plaintext V2 messages remain rejected on the V1 socket.

The TV remains the only queue and playback authority: queue insertion resolves IDs through the TV-owned approval and availability registry; the existing queue and playback implementations enforce command IDs, expected revisions, duplicate handling and durable queue-to-current handoff. The existing YouTube IFrame driver is used; no second player or queue was added.

## Focused verification

| Check | Result |
| --- | --- |
| Default gate closed and V1 mutation allowed | PASS — gate unit test |
| Explicit debug request with all prerequisites opens gate | PASS — gate unit test |
| Missing authority, TLS identity, eligibility or TV key closes gate | PASS — gate unit test |
| Release runtime cannot open gate when requested | PASS — gate unit test; release Gradle field is hardcoded false, no release APK built |
| Authenticated participant adds an eligible video and both clients see one queue revision | PASS — V2 hub loopback socket test |
| Unapproved ID, fabricated `approved` flag and stale queue revision rejected | PASS — V2 hub loopback socket test |
| Duplicate queue command and unauthenticated mutation rejected | PASS — V2 hub loopback socket test |
| Authority callback closed blocks queue and playback writes | PASS — V2 hub loopback socket test |
| Playback command reaches the existing `TvSharedPlayback` driver, and two clients receive the same snapshot | PASS — V2 hub loopback socket test with recording driver |
| Durable current/upcoming recovery and stale playback rejection | PASS — focused playback tests |
| TV debug APK built with the key-safe script and explicit test flag | PASS — `tools/build-tv-with-youtube.ps1 -EnableV2TestWrites`; generated debug BuildConfig shows flag `true` |
| Live pinned-WSS queue and YouTube playback on emulators | NOT TESTED — APK not installed |

The selected Gradle test run contained **8 tests, 0 failures, 0 errors**. The socket tests use a loopback test server and recording playback driver; they do not prove live WSS, video frames or audible sound. No mobile source changed, so Flutter analysis and a mobile build were outside this phase's requested validation.

## Exact files changed

- `tv_app/app/build.gradle.kts` — debug-only Gradle property and release-hardcoded denial.
- `tools/build-tv-with-youtube.ps1` — optional test-build switch; existing ignored key flow retained.
- `tv_app/app/src/main/java/com/koke/tv/TvV2DebugWriteGate.kt` — test gate and V1 isolation predicate.
- `tv_app/app/src/main/java/com/koke/tv/PairingServer.kt` — prerequisite-gated V2 wiring and V1 mutation exclusion.
- `tv_app/app/src/main/java/com/koke/tv/V2SessionHub.kt` — authoritative mode reported only when both write gates and TV authority are active.
- `tv_app/app/src/test/java/com/koke/tv/TvV2DebugWriteGateTest.kt` — gate and release-denial tests.
- `tv_app/app/src/test/java/com/koke/tv/V2SessionHubSocketTest.kt` — flagged-session mode, unapproved ID and stale revision checks.
- This report, `docs/05-API-AND-COMMUNICATION.md`, `README.md`, `PROJECT_STATUS.md`, and `CHANGELOG.md`.

## Remaining limits and next action

The flagged APK is a development artifact and has not been installed. A real owner-opened V2 session with a TV-approved video must still verify pinned WSS joining, two-phone queue convergence, player control, restart recovery and human-confirmed audio. Installing the flagged APK temporarily blocks V1 playback mutations for that TV process; installing a normal unflagged build restores V1 authority without changing the persistent latch. No production V2 activation or V1 data migration is part of this phase.
