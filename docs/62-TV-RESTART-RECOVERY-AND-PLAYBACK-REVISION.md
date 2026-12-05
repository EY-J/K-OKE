# Phase 8J — TV restart recovery and stale playback revision

**Status (2026-11-22): diagnosis completed and focused fixes built; updated APKs not installed or live-tested.** This phase did not clear application data, change the authority latch, disable stale-revision checks, or alter WSS certificate pinning and TV karaoke eligibility.

## Observed state and root cause

The owner reported that after restarting the TV app, both phones reconnected and the TV showed two participants. Phone 2 showed queue revision 7 with **TOUCH BY TOUCH – Joy (HD Karaoke)**, but the TV displayed `UP NEXT: 0`; a playback command returned `stale_playback_revision`. The exact phone command revision and pre-restart playback record were not captured.

Read-only inspection of the installed TV app's active session-scoped `AtomicFile` through `run-as` found a valid schema-2 snapshot:

| Field after TV restart | Observed value |
| --- | --- |
| Upcoming queue revision | 7 |
| Upcoming count | 1 |
| Upcoming title | TOUCH BY TOUCH - Joy (HD Karaoke) |
| Playback revision | 0 |
| Playback status | `idle` |
| Current song / playback ID | absent / absent |
| Position / duration | 0 ms / 0 ms |
| Stored playback command count | 0 |

The TV queue **was restored**. No current song exists in the inspected snapshot. Because no copy of the file was captured before the restart, this evidence cannot establish whether a current song existed beforehand. In the observed post-restart state, the song is upcoming, not current. The TV's `UP NEXT` text used `MainActivity.upcomingTitles`, a V1 phone-snapshot list; it did not read the V2 TV-owned queue. That explains its displayed zero without implying loss of the V2 queue.

The installed TV APK matched the previous Phase 8I.5 flagged debug APK byte-for-byte before this phase's build. Its package was debuggable, its persistent V2 authority file was absent, and the command reached the TV playback revision validator rather than the read-only gate. These observations support that the temporary debug test gate survived the app restart while the one-way production authority latch remained in V1 mode. The installed APK was not changed during diagnosis.

The phone's V2 projection kept its prior playback revision across `_resume()`. Although `_joined()` withheld controls until `SESSION_SNAPSHOT`, `SharedSessionProjection.applyPlayback()` ignored any TV revision lower than the cached value. An authoritative snapshot with TV playback revision 0 could therefore leave an older nonzero phone revision in place while setting `_hasSnapshot=true`. A subsequent command used that cached revision, and `TvSharedPlayback.command()` correctly rejected it as stale. With the inspected TV revision at 0 and nonnegative client revisions, the rejected request necessarily carried a revision greater than 0; its exact number was not logged. The phone then requested another snapshot after the rejection, but the same monotonic filter could ignore revision 0 again.

## Revision sequence and fixes

1. TV storage loaded queue revision 7 and playback revision 0, with one upcoming song and no current song.
2. After pinned-WSS authentication, TV `SESSION_SNAPSHOT` reported its authoritative queue and playback revisions. WebSocket message order and command acknowledgment correlation remain unchanged.
3. Before the fix, a phone with a higher cached playback revision ignored the lower TV revision, then sent that stale value. The TV correctly rejected it; no queue mutation or playback start occurred.
4. The phone now clears its V2 projection at the start of reauthentication. A complete `SESSION_SNAPSHOT` atomically replaces both cached queue and playback views, even if the TV's revision is lower. Incremental `QUEUE_UPDATED` and `PLAYBACK_STATE` broadcasts remain monotonic. Controls still require a received authoritative snapshot.
5. The TV's existing `UP NEXT` label now selects the TV-owned upcoming titles while V2 is the active debug authority. It retains the V1 list for normal V1 operation. This display correction does not mutate either queue.

For this observed queued-only state, a fresh `PLAY` uses expected playback revision 0. If accepted, the existing durable handoff should move the song to current, increment playback revision to 1 and queue revision to 8, then load the existing IFrame player. This last step is **unit-tested only** against an injected driver; it was not attempted on the installed emulator APK in this phase.

## Validation actually run

| Check | Result |
| --- | --- |
| Installed TV APK identity and debug flag | PASS — installed APK matched the previous flagged build; debug package flag present |
| TV schema-2 queue and playback state after reported restart | PASS — read-only `run-as` inspection above |
| Current-song restoration as interrupted | PASS — existing focused TV JVM test with recreated persistence; not rechecked by a live Android restart |
| Populated upcoming queue with idle playback survives recreation | PASS — new focused TV JVM test |
| Stale playback revision rejected without consuming queue | PASS — new focused TV JVM test |
| Fresh revision 0 selects song and survives another recreation as interrupted | PASS — new focused TV JVM test with recording player driver |
| Two phone projections converge on one lower-revision TV snapshot | PASS — focused Flutter test |
| Fresh phone command encodes TV revision 0 | PASS — focused Flutter test |
| Existing V2 hub broadcast/reconnect snapshot | PASS — selected loopback TV test |
| Flutter analysis | PASS — `flutter analyze --no-pub`, no issues |
| Focused Flutter tests | PASS — `flutter test test/shared_session_test.dart --no-pub`, 13 tests |
| Focused TV tests | PASS — 5 selected tests, 0 failures |
| Key-safe flagged TV debug build | PASS — `tools/build-tv-with-youtube.ps1 -EnableV2TestWrites`; generated debug flag remained true |
| Updated phone/TV APKs installed and two-phone live retry | NOT TESTED — installation was deferred until diagnosis and report completion |

The TV tests use in-memory persistence and a recording driver. They do not verify audible playback, real Android `AtomicFile` recovery of a populated **current** song, or a post-fix two-phone WSS session. No complete TV or Flutter suite was run. The mobile APK was not rebuilt; Flutter analysis and focused tests checked the Dart changes.

## Exact changed files

- `mobile_app/lib/feasibility/shared_session.dart` — reset stale V2 projection on resume and treat a complete TV snapshot as authoritative regardless of prior revision.
- `mobile_app/test/shared_session_test.dart` — lower-revision restart snapshot, two-phone convergence and fresh-command revision checks.
- `tv_app/app/src/main/java/com/koke/tv/PairingServer.kt` — expose TV-owned upcoming titles for the active V2 display path.
- `tv_app/app/src/main/java/com/koke/tv/MainActivity.kt` — display V2 upcoming count/title in the existing TV queue label when V2 is active.
- `tv_app/app/src/test/java/com/koke/tv/TvSharedPlaybackTest.kt` — queued-only restart, stale reject, fresh handoff and interrupted recreation test.
- This report, `PROJECT_STATUS.md`, and `CHANGELOG.md`.

## Remaining limits

The pre-restart current-song state and exact stale revision sent by Phone 2 were not captured. A second phone can legitimately receive a stale rejection if another phone wins a simultaneous command; the client refreshes the TV snapshot afterward rather than weakening revision validation. Updated APKs must still be installed without clearing data to verify the actual V2 UI, two-phone revision convergence, current-song interruption recovery, and successful playback. Production V2 writes and the permanent V1-to-V2 cutover remain disabled.
