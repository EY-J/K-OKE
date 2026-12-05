# Phase 8I.4 — phone V2 shared-session integration

**Status (2026-11-22): Flutter V2 client and controls implemented; production shared writes remain disabled.** V1 remains the live phone-owned path. This phase did not change TV source, the TV authority latch, approval records, pairing credentials, or app data.

## Implementation

The existing `SharedSessionConnection` retains its certificate-pinned WSS socket and participant authentication. It now serializes V2 queue and playback requests with unique command IDs, session/participant IDs, a monotonic sequence, and the TV snapshot's expected queue or playback revision. Add sends **only** the video ID; the TV remains responsible for karaoke eligibility and display metadata. The supported client operations are Add, Remove, Reorder, Clear, Play, Pause, relative Seek, Replay, Next and Stop. The TV's unsupported `PLAY_NOW` message is not used.

Command acknowledgments are matched to their request IDs. The client sends a snapshot request after each acknowledgment and waits for the authoritative TV view before sending the next mutation. Rejections, stale revisions and unknown outcomes appear as errors; no optimistic queue or playback change is made. After an acknowledgment timeout or snapshot failure, the client disables further writes until a fresh authoritative snapshot arrives. Socket loss fails pending requests, reconnects through the existing pinned credential path, and requests a new snapshot. Broadcast queue and playback updates from the TV are applied monotonically, so other participants can converge on the same TV state once the server enables shared writes.

The existing V2 panel now displays current playback and upcoming entries, a separate karaoke search input, candidate Add action, queue Remove/Reorder/Clear, and remote controls. Search uses the existing karaoke search implementation. Candidates are labeled as candidates, since phone metadata or local approval does **not** establish TV eligibility. The existing V1 search, queue, controls and SQLite data retain their handlers and are never automatically redirected to V2.

The installed TV currently reports `foundation_read_only` and keeps production queue/playback gates closed. The phone shows its V2 controls disabled unless an authenticated TV snapshot advertises `tv_authoritative`. The client code is ready for a later controlled cutover, but this phase does not activate one.

## Focused validation

| Check | Result |
| --- | --- |
| V2 command envelope contains protocol 2, IDs, sequence, expected revision and no approval flag | PASS — focused Flutter unit test |
| TV snapshot updates queue/current playback without local optimistic mutation | PASS — focused projection test |
| Stale-revision rejection keeps cached TV state unchanged | PASS — focused acknowledgment/projection test |
| Newer reconnect snapshot restores the TV queue and playback state | PASS — focused projection test |
| V2 command model is separate from V1 queue and rejects a V1 message type | PASS — focused isolation test |
| `flutter analyze --no-pub` | PASS — no issues |
| `flutter test test/shared_session_test.dart --no-pub` | PASS — 11 tests, including the five new V2 cases |
| Key-safe mobile debug build | PASS — `tools/build-mobile-with-youtube.ps1`; existing ignored key was supplied without printing it |
| Live two-phone V2 queue/control synchronization | NOT TESTED — TV production write gates remain closed; no APK installed |

The tests validate serialization, projection and isolation at the Flutter unit level. They do not exercise an actual WSS command/ack exchange or a TV cutover.

## Exact files changed

- `mobile_app/lib/feasibility/shared_session.dart` — V2 mutation envelopes, request correlation, pending-command handling, TV snapshot projection, reconnect recovery and read-only gate.
- `mobile_app/lib/main.dart` — separate shared-session search, TV queue display and gated V2 controls in the existing panel.
- `mobile_app/test/shared_session_test.dart` — five focused V2 command, snapshot, rejection, recovery and isolation tests.
- This report, `PROJECT_STATUS.md`, and `CHANGELOG.md`.

## Remaining blockers

The TV still hardcodes `foundation_read_only`, keeps its V2 mutation flags false, and has not performed the owner-authorized V1-to-V2 cutover. A later milestone must change the TV mode and gates only after its explicit readiness checks, then perform a controlled real WSS two-phone test. Until then, the phone's shared controls remain disabled, V1 remains authoritative, and actual V2 playback, audio and multi-phone synchronization are unverified. No APK was installed in this phase.
