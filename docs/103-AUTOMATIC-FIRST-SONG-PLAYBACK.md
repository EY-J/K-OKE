# Automatic first-song playback

Date: 2026-11-26

## Implementation

A successful authenticated V2 QUEUE_ADD now triggers the TV playback coordinator while the TV session is idle and has no current song. The coordinator selects the first eligible upcoming entry, commits its removal and the new current playback record in one persistent queue write, assigns a new playback ID, increments queue and playback revisions, and dispatches load to the existing YouTube IFrame driver. The same queue promotion helper remains in use for manual Play and Next. The TV broadcasts the resulting authoritative queue and playback snapshots to every connected phone.

A second or rapid add sees a current song in loading or playing state and remains in Upcoming. Duplicate videos retain separate queue entry IDs. A paused, interrupted, or errored current song is not replaced by an add. A failed storage commit leaves the queued entry and previous playback state intact. A player dispatch error records an error state with the song retained as current for manual recovery; it does not report Playing. Only a real IFrame PLAYING event confirms playback.

The phone displays Starting on TV while waiting for an actual playback event and Playing now only after the authoritative TV state reports playing. Error and interruption states receive warning feedback. Existing Home, Discover, Songbook, and YouTube search Add actions use the same shared queue command path.

## Files changed

- tv_app/app/src/main/java/com/koke/tv/TvSharedPlayback.kt: idle first-song promotion through the existing durable handoff.
- tv_app/app/src/main/java/com/koke/tv/V2SessionHub.kt: invoke autoplay after an accepted authenticated add and broadcast snapshots.
- tv_app/app/src/test/java/com/koke/tv/TvSharedPlaybackTest.kt: first add, duplicate/upcoming, paused state, FIFO, failure, and concurrency checks.
- tv_app/app/src/test/java/com/koke/tv/V2SessionHubSocketTest.kt: authoritative queue/playback broadcasts and restart expectations.
- mobile_app/lib/main.dart: distinguish accepted add, loading, actual playing, and failure in phone notices.
- mobile_app/test/floating_search_test.dart: verify phone notice waits for TV playing confirmation.
- docs/103-AUTOMATIC-FIRST-SONG-PLAYBACK.md, PROJECT_STATUS.md, CHANGELOG.md: this record.

## Validation

- Focused TV JVM: TvSharedPlaybackTest 20 passed; V2SessionHubSocketTest 9 passed.
- Focused Flutter: 69 tests passed across floating_search_test.dart, discovery_home_test.dart, remote_ui_test.dart, and shared_session_test.dart.
- Flutter analyze: no issues.
- Key-safe TV debug build: passed. APK: tv_app/app/build/outputs/apk/debug/app-debug.apk.
- Key-safe mobile debug build: passed. APK: mobile_app/build/app/outputs/flutter-apk/app-debug.apk.
- No APK was installed and no live YouTube picture or audio was claimed.

## Limits and live verification

A disconnected phone cannot submit a TV-authoritative V2 queue mutation. Offline queuing would require a separate, explicitly designed pending-command system; this change does not acknowledge an add that the TV has not accepted.

Install both APKs without clearing data, join and activate the shared session, then add a karaoke result while idle. Confirm it becomes Now Playing without pressing Play, the TV loads and actually plays it, and both phones show the same current song and queue revisions. Add a second and a duplicate to confirm both remain upcoming. Repeat with a paused current song to confirm it stays paused. Actual video and audible sound require direct human verification.