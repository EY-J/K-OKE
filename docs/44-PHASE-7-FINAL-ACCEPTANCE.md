# Phase 7.1 — final search and playback acceptance

**Result (2026-11-21): NOT ACCEPTED.** The three approved videos advanced in order after real YouTube endings and the TV returned to IDLE, but Bahay Kubo was silent during that run and again on a separate replay. The 45-second stalled-load path has not been exercised on an emulator. Phase 8 should wait for these gaps to be resolved or explicitly accepted.

## Test setup and evidence rules

- TV: Android TV emulator `emulator-5554`, TV app 0.5.0. Phone: Android emulator `emulator-5556`, phone app 1.0.0. Both ran the installed Phase 7 debug APKs; this acceptance pass changed no application source and did not rebuild or reinstall them.
- Existing Git-ignored YouTube API configuration was present. No key value was read into this report or printed.
- Both AVDs were restarted without data loss after the first Totoy Bibo playback was silent. The saved authenticated pairing reconnected without a new QR scan. The natural-ending run therefore includes a recovered Totoy session, rather than one uninterrupted launch-to-end session.
- A TV `playing` state, advancing time, unmuted IFrame, and visible lyric frames count only as visual or diagnostic evidence. Audible results below come from the owner's direct listening through the PC speakers.

## Three-song natural-ending run

| Step | Video and queue evidence | Audible evidence | Result |
| --- | --- | --- | --- |
| Search ordinary titles and queue three approved songs | Totoy Bibo, Zombie, then Bahay Kubo were added in order; the phone and TV mirrored the queue. Queue (historical screenshot excluded from public repository) | Not applicable | PASS |
| Totoy Bibo, `0001` | Timed lyrics and moving picture; after both AVDs restarted, the paired session resumed. Totoy ended naturally and Zombie started without Skip. Recovered TV (historical screenshot excluded from public repository) | Owner confirmed audible after the full restart. Initial attempt was silent. | PASS after recovery; intermittent silence observed |
| Zombie, `0002`, `aS2mCY0o12k` | Correct video and about 331.8-second duration; started automatically and ended naturally. TV (historical screenshot excluded from public repository) | Owner confirmed audible. | PASS |
| Bahay Kubo, `0003`, `gKQSNuRQZJ0` | Correct video, timed lyrics, about 112.2-second duration, no upcoming songs; started automatically and ended naturally. TV (historical screenshot excluded from public repository), phone (historical screenshot excluded from public repository) | Owner reported **silent**. A separate replay was also silent. | **FAIL: audible backing** |
| Final state | TV showed IDLE; phone queue was empty, with Bahay Kubo last completed. TV (historical screenshot excluded from public repository), phone (historical screenshot excluded from public repository) | Not applicable | PASS |

This run proves queue order, natural terminal events and final IDLE on the emulator. It does **not** pass the requirement that all three songs have audible backing in the same run. Bahay Kubo was audible in a previous Phase 4.1 session; its current silence does not establish that the uploaded source lacks audio.

## Search, errors, controls, and recovery

| Check | Result and evidence |
| --- | --- |
| Ordinary-title live search | PASS. Totoy Bibo, Zombie, and Bahay Kubo searches returned their approved results, with other automatically filtered results kept distinct. The live key remained configured. |
| Rapid successive search, newer-result priority, repeated in-flight query | PASS in the 75 Flutter tests; not independently timed on the emulator in this pass. |
| Empty search, malformed API response, quota error, temporary network failure, queue preservation on API error | PASS in local Flutter fixture/controller tests. Live quota exhaustion and network faults were **NOT TESTED**; no production quota was intentionally exhausted. |
| Normal YouTube loading | PASS on the three approved videos above. |
| Unavailable video and phone error reporting | PASS on the development-only raw-ID diagnostic. The mistyped historical Zombie ID `aS2mCYOo12k` produced visible YouTube “Video unavailable,” TV error 150, and matching phone error text. TV (historical screenshot excluded from public repository), phone (historical screenshot excluded from public repository). This ID is not a public queue entry; its error does not prove the actual corrected upload disallows embedding. |
| 45-second stalled-load notification and queue advancement after timeout | **NOT TESTED** on emulator. The timer is scoped to video and playback ID in `MainActivity.kt`, but no controlled stalled-load harness was available. A build alone is not proof of the timer firing. Queue advancement on a playback error and stale terminal deduplication pass Flutter tests only. |
| Pause, resume, and ±10-second seek | PASS. Totoy paused near 2:14; forward seek moved to 2:24, backward seek returned near 2:14, then playback resumed. Owner confirmed backing remained audible after resume. Paused (historical screenshot excluded from public repository), forward (historical screenshot excluded from public repository), backward (historical screenshot excluded from public repository), resumed (historical screenshot excluded from public repository). |
| Replay | PASS for visible reloading. Bahay Kubo replay remained silent; a later Totoy replay became audible after the owner corrected an initial “silent” report. Bahay replay (historical screenshot excluded from public repository), Totoy (historical screenshot excluded from public repository). |
| Controlled connection drop | PASS. While Totoy played with one Zombie upcoming, the TV test control dropped the link. Saved pairing reconnected, Totoy continued at an advanced position, the one Zombie entry remained, Totoy ended naturally, and Zombie started once. Owner confirmed Zombie audible after recovery. Before (historical screenshot excluded from public repository), after (historical screenshot excluded from public repository), follow-up (historical screenshot excluded from public repository). No duplicate playback was observed. |
| Next, Remove, Clear, Stop | PASS. Next with no upcoming entry returned the TV to IDLE. Remove and Clear each reduced a one-song upcoming queue to zero. Stop returned the TV to IDLE while retaining its one upcoming Zombie entry. Next (historical screenshot excluded from public repository), Remove (historical screenshot excluded from public repository), Clear (historical screenshot excluded from public repository), Stop (historical screenshot excluded from public repository). |
| Phone process restart and queue persistence | PASS. Force-stop/relaunch restored authenticated connection without QR and the one upcoming Zombie entry from SQLite. It was cleared after the check. Phone (historical screenshot excluded from public repository). |
| Physical Android TV, iOS, acoustic telemetry | **NOT TESTED**. A physical TV was not connected; the app has no independent acoustic-output sensor. |

## Audio investigation and limitations

During the silent Bahay Kubo replay, TV diagnostics reported IFrame volume 100, `isMuted=false`, playing state, Android music stream 15/15 and unmuted, active music, visible hardware-accelerated WebView. Those values did not correspond to audible output and do not isolate the fault. A subsequent native Media3 test-tone attempt returned “Phone media grant expired; reconnect the phone,” so it did not provide a valid comparison in that moment. No confirmed root cause or application fix was found. The earlier [audio investigation](42-AUDIO-CONTINUITY-AND-PLAYBACK-RELIABILITY.md) documents other intermittent sessions.

Relevant TV Logcat lines (`KokeYouTubeWebView`, local emulator time):

```text
11-21 04:10:42.614 attached hardwareAccelerated=true layerType=0 size=1000x563
11-21 04:10:44.807 audio iframeVolume=100 iframeMuted=false iframeState=1 visibility=visible musicStream=12/15 streamMuted=false musicActive=true gestureRequired=false
11-21 04:13:11.486 audio iframeVolume=100 iframeMuted=false iframeState=1 visibility=visible musicStream=15/15 streamMuted=false musicActive=true gestureRequired=false
```

These are player diagnostics, not an acoustic recording. No decisive Android audio error was identified in this pass.

## Automated validation and changes

- `flutter analyze --no-pub`: **PASS**, no issues.
- `flutter test --no-pub -r compact`: **PASS**, 75/75 tests.
- Mobile and TV APK builds: **NOT RERUN** in this acceptance pass because no application source changed. The installed Phase 7 APK builds are documented in [Phase 7](43-SEARCH-AND-PLAYBACK-RELIABILITY.md).
- Application files modified: **none**. Documentation created: this report and `docs/screenshots/phase71-*.png`; documentation updated: `README.md`, `PROJECT_STATUS.md`, `CHANGELOG.md`.
- No SQLite data or pairing credentials were cleared. Normal test queue entries were removed at the end.

**Next gate:** reproduce Bahay Kubo audio on a physical Android TV and in a controlled, data-preserving emulator run; capture output-path diagnostics when it fails. Separately exercise the stalled-load watchdog with a bounded test mechanism and verify the phone error and one-time queue advancement. Keep Phase 8 on hold until the acceptance result is resolved.
