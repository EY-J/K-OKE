# Phase 8J.5 — `invalid_playback_state` investigation

Date: 2026-11-23. Status: cause of the PLAY rejection established; recovery behavior proposed, not implemented.

## Observed state and evidence

For request `as44x9a6mIiw2eY_8fbHXQ`, Phone 1 sent PLAY with expected playback revision 1 and queue revision 14. The TV received revision 1 while its own playback revision was 1. The TV's first `revision_validation accepted=true` event confirms the revision matched. Its subsequent `accepted=false reason=invalid_playback_state` event is from a different validation step. The command acknowledgment and the phone's later authoritative snapshot both retained playback revision 1 and queue revision 14.

A read-only inspection of the currently installed TV app's session-scoped queue file found: upcoming count 0; current video `Ee7cb8alwy8` present; playback ID present; playback status `error`; position and duration both 0 ms; playback revision 1; queue revision 14. No app data, PIN, or credential was changed or printed. Thus the song has already been durably handed off from upcoming to current. The record identifies a YouTube source, but **does not prove the IFrame prepared or rendered the video**.

## Exact command path

1. `V2SessionHub.authenticatedMessage` checks the authenticated socket, participant/session binding, credential, message ID and sequence, then routes `PLAY` to `playbackCommand`.
2. `V2SessionHub.playbackCommand` preserves the debug write/authority gate and calls `TvSharedPlayback.command` with the phone's expected playback revision.
3. `TvSharedPlayback.command` checks persistent replay history, then confirms `revision == expectedRevision`. For this request both were 1. It also checks the current playback ID.
4. In the PLAY branch, when `current != null`, the code accepts only `paused`, `ended`, `requested_pause`, or `interrupted`. The persisted state was `error`, so line 162 returns `invalid_playback_state` before committing a revision or dispatching a player action.
5. `V2SessionHub` sends `COMMAND_ACK accepted=false`; the phone refreshes and applies the same authoritative TV state. This is not a stale-revision failure.

## Timeout relationship and player state

`MainActivity.watchYouTubeLoad` starts a 45-second timer when the TV loads a YouTube video. If the same video/playback ID remains in `loading`, `buffering`, or `cued`, it sets the Activity player to `error`, reports “YouTube playback timed out,” and calls `publishV2PlayerEvent("error")`. That event reaches `PairingServer.observeV2Playback` and `TvSharedPlayback.observe`, which persists `error` **without incrementing playback revision or removing current/upcoming songs**. The live 0/0 duration is consistent with no measured playback duration. The exact reason the IFrame failed to start is not established by this record: API readiness, embedding, network, WebView initialization and actual video frames were not independently captured for this attempt.

`TvYouTubePlaybackDriver` posts accepted actions to `MainActivity.executeV2PlayerAction`. `load` calls the existing `loadYouTube(..., force = true)`, which sets the YouTube source, resets loading state, asks the existing IFrame player to load, and starts the timer. The rejected PLAY never reaches this driver. Simply calling the current `play` action after an error would rely on a prepared WebView; the 0/0 record provides no such evidence.

## Diagnostic naming

`TvSharedPlayback.command` emits `revision_validation accepted=true` immediately after matching revisions. Its shared `reject(reason)` helper previously emitted `revision_validation` for **every later rejection**, including `invalid_playback_state`. The two events did not indicate contradictory revision checks. The helper now emits `command_validation` for non-revision rejections and includes the current state and whether a current entry exists. A genuine stale revision still emits `revision_validation`. This is a diagnostic-only correction, separate from the proposed recovery fix.

## Smallest safe recovery proposal — not implemented

On an explicit PLAY for a current song whose TV-owned status is `error`, retain existing authentication, eligibility, playback-ID, idempotency, and expected-revision checks. If they pass, durably transition the same current entry to `loading`, increment playback revision once, retain the upcoming queue, and dispatch the existing `load` action for the same approved video and playback ID. `load` must force the existing IFrame to prepare again and restart the 45-second timer; position restoration should use the measured saved position only when valid. Do not mark it PLAYING until the IFrame reports PLAYING. A repeated timeout should remain an error and require another explicit user action or Next; no automatic retry loop. The underlying YouTube timeout must be investigated separately if the reload also fails.

## Regression test plan for a later fix

- Unit test: PLAY in `error` with current approved video and matching playback ID/revision reloads the same video, increments revision once, keeps upcoming order, and starts as `loading`.
- Unit test: stale revision, stale playback ID, duplicate command, revoked video and persistence failure still reject without consuming or duplicating a song.
- Unit test: ordinary PLAY from paused/interrupted and PAUSE from playing retain current behavior; PLAY from `loading` does not create a duplicate load.
- Driver test: recovery uses the existing `load` path, not `play` on an unprepared IFrame; a real PLAYING event alone confirms state, while another timeout persists `error` without queue advancement.
- Emulator check after approved recovery change: reproduce timeout or controlled player error, press PLAY, confirm reload, video preparation and actual picture/audio separately; verify both phones receive one updated revision and the queue stays synchronized.

The only source edit was the diagnostic event name and fields in `TvSharedPlayback.kt`. No playback fix, APK installation, queue reset, authentication change, or YouTube configuration change was made in this investigation. The diagnostic source edit has not been installed on the TV.

Focused validation after that edit: `TvSharedPlaybackTest` passed 10 JVM tests with zero failures or errors. No APK build or emulator playback test was run for the diagnostic rename.
