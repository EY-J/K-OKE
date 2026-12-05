# Queue confirmation and repeated songs

## Change

The TV previously rejected a second `QUEUE_ADD` for a video ID already in upcoming or current playback. Its stored-state decoder also required video IDs to be unique. These were the queue-level restrictions; the phone's search-result deduplication and catalog rules were left unchanged.

The V2 TV queue now identifies each occurrence by its existing UUID queue-entry ID. Add creates a new ID for every accepted occurrence. Remove and reorder continue to use those IDs, and the atomic queue-to-current handoff selects and removes one entry ID at a time. Stored current and upcoming entries may share a video ID but may not share an entry ID. Command IDs, expected revisions, authentication, eligibility checks, and revocation remain in force.

The phone's Add to queue action now shows a floating 2.6-second dark-navy notification after the TV accepts the command and the phone requests its authoritative snapshot. It includes a check icon, the song title, and the available upcoming count. Rejection or transport failure shows an error notification. The notification uses the Home scaffold's SnackBar layer, above the floating search interface and keyboard. A replacement notice removes the prior one so a single operation does not stack messages. The existing search handler and V2 command path are reused.

## Verification

| Check | Result |
| --- | --- |
| Focused TV queue and playback JVM tests | PASS — 28 tests |
| Focused phone search, shared-session, and remote UI tests | PASS — 35 tests; changed search tests rerun after count assertion |
| Flutter analysis | PASS — no issues |
| Key-safe mobile debug APK | PASS |
| Key-safe TV debug APK with existing debug-only V2 write flag | PASS |
| Live two-phone repeat queue and actual YouTube playback | NOT TESTED — APKs not installed |

Build outputs: `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` and `tv_app/app/build/outputs/apk/debug/app-debug.apk`. The mobile APK was rebuilt after final source formatting. Both builds used the existing key-safe scripts, and the TV build used the established debug-only V2 write flag. No credentials were printed.

The TV tests cover three copies with distinct IDs, reordering/removing one occurrence, persistence recreation, adding while the video is current, and natural completion into the next copy with a new playback ID. The phone tests cover accepted and rejected notifications while search is open, plus preservation of repeated IDs in two authoritative snapshot projections.

## Changed files

- `tv_app/app/src/main/java/com/koke/tv/TvSharedQueue.kt` — remove video-ID-only queue restrictions; keep entry-ID uniqueness.
- `tv_app/app/src/test/java/com/koke/tv/TvSharedQueueTest.kt` and `TvSharedPlaybackTest.kt` — repeat-entry and playback regression tests.
- `mobile_app/lib/main.dart` — floating Add to queue confirmation and failure feedback.
- `mobile_app/test/floating_search_test.dart` and `shared_session_test.dart` — notification and duplicate-snapshot tests.
- `docs/67-OPEN-KARAOKE-PLAYBACK-AND-HANDOFF.md`, `PROJECT_STATUS.md`, and `CHANGELOG.md` — current queue policy.

## Remaining live check

Install the new APKs only when authorized. On a joined V2 session, add the same searchable karaoke video three times from the phone. Confirm three distinct upcoming rows on both phones, remove and reorder one occurrence, then let one finish naturally and confirm the next copy loads with a new playback identity. Verify picture and sound with a human listener. The IFrame bridge currently identifies callbacks by video ID, so an unusually late callback from a prior run of the *same* video cannot be independently distinguished at that bridge; state-machine tests cannot prove that rare live timing case absent.
