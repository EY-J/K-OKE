# YT-01 — Official YouTube IFrame player proof

**Status of the original YT-01 run (2026-11-18):** The authenticated phone-to-TV load and official player API ran on the Android TV emulator, but its captured player was black and audio was unverified. [YT-01.1 diagnosed the zero-height iframe and verified picture and audible sound after a fix](30-YOUTUBE-WEBVIEW-RENDERING-DIAGNOSIS.md). The table below is historical evidence from the original run; physical TV playback remains unverified.

## Implementation

The paired phone sends `youtube.load` with protocol version 1, a unique command ID, its active session ID, and a validated 11-character video ID. The TV reuses its existing authenticated WebSocket, command acknowledgement, bounded deduplication cache, and `playback.status` messages. An accepted acknowledgement means the TV registered the request; it does not mean the video was displayed or heard. Existing phone Play, Pause and Seek commands route to the active player. The original QR pairing, phone-hosted test tone, Media3 playback, Commons proof, heartbeat and reconnection paths remain.

The TV uses a native WebView inside Compose `AndroidView`. A bundled HTML page loads the [official YouTube IFrame Player API](https://developers.google.com/youtube/iframe_api_reference), keeps its standard controls, and reports ready, state, time, duration, errors and autoplay-blocked events. The WebView uses `loadDataWithBaseURL("https://com.koke.tv/", …)` for the current application ID and supplies `https://com.koke.tv` as the matching `origin`. A nonce limits unsolicited JavaScript bridge events. The test UI does not download or extract YouTube media and does not add a song catalog or search.

The phone accepts a bare video ID or `youtube.com/watch?v=`, `youtu.be/`, `youtube.com/embed/`, and `youtube.com/shorts/` URLs. It validates the exact host and ID before sending the existing socket command and waits for `command.ack`. Player state and error feedback then come from `playback.status`.

## Verification performed

| Check | Result | Evidence / limit |
| --- | --- | --- |
| TV `assembleDebug` | PASS | Final debug APK built after the source-switch fix. |
| Mobile `flutter analyze` | PASS | No issues after the final UI wording change. |
| Mobile `flutter test` | PASS | Seven tests, including supported YouTube URL formats and invalid IDs. |
| Mobile `flutter build apk --debug` | PASS | Final debug APK built. |
| TV and phone emulator install and QR pairing | PASS | API 36 Android TV AVD and Android phone AVD connected through the existing QR flow; both interfaces displayed connected. The TV AVD clock had to be synchronized before its short-lived QR offer would be accepted. |
| `youtube.load` from phone | PASS | Entered official API demo video ID `M7lc1UVf-VE`; phone displayed the last requested ID, TV displayed the same ID and YouTube status. This video is a player test, not a karaoke catalog result. |
| IFrame API readiness / metadata | PASS | TV reported a 500 × 281 CSS pixel viewport on its 1920 × 1080, density-320 AVD, duration 1343.7 seconds, and advancing time. Android accessibility exposed the YouTube video title and player controls. |
| Phone Play and Pause | PASS for command/state | Phone Pause changed the TV IFrame state to paused; subsequent load/play changed it to playing. Actual sound was not confirmed. |
| Phone Seek | PASS for command/state | Phone seek moved reported TV position from about 41 seconds to 1081 seconds while paused. Video frames at the new position were not confirmed. |
| Switch back to original test tone | PASS | TV returned to its Media3 30-second phone tone screen and cleared the YouTube panel; phone control advanced the tone to about 26 seconds. Phone host recorded HTTP 200. A fresh HTTP 206 was not observed in this short-file run; prior Phase 0.5C/Phase 1B range tests are recorded separately. |
| Switch from tone back to YouTube | PASS for command/state | The same ID loaded again; TV returned to YouTube playing state and duration. |
| Visible video frames | **NOT VERIFIED** | ADB screenshots captured a uniformly black player rectangle despite API state and decoder activity. The cause may be video surface capture or rendering; it is not established. Do not treat the API's playing state as visual proof. |
| Audible YouTube playback | **NOT VERIFIED** | The emulators ran headless; no human listened to their audio. |
| Physical Android TV playback and D-pad | **NOT TESTED** | No physical TV or stick was available. D-pad focus is implemented but needs human verification with the visible YouTube controls. |
| Autoplay-blocked and non-embeddable video errors | **NOT TESTED** | The callbacks and user messages are implemented; these conditions were not reproduced. |
| YouTube WebSocket reconnection | **NOT TESTED** | The existing session-resume path was preserved; no dedicated YT-01 reconnection run was recorded. |

The black player area and connected UI are captured in TV emulator screenshot (historical screenshot excluded from public repository). The phone screenshot (historical screenshot excluded from public repository) shows the temporary input and player status. Screenshot capture cannot prove audible playback.

## Manual visual and audio verification

1. Build/install the TV and phone debug APKs using [build instructions](12-BUILD-AND-DEPLOYMENT.md). Open the TV app and pair the phone through its QR flow. For two emulators, run `tools/emulator-bridge.ps1` first; confirm the emulator clocks agree so the QR offer has not expired.
2. On the phone, scroll to **YOUTUBE PLAYER TEST**. Enter `https://www.youtube.com/watch?v=M7lc1UVf-VE` and press **PLAY ON TV**. Confirm the TV shows that ID and the phone receives an acknowledgement. This official API demo is for player plumbing only.
3. Watch the TV or a visible TV emulator window and listen to its audio output. Confirm actual picture, sound, standard YouTube controls and branding. If autoplay is blocked, use the visible player controls; the TV also displays an instruction.
4. Press phone **Pause** and **Play**, then seek forward and backward with the phone slider. Confirm picture and sound follow each operation, not just the reported position. Use the TV **Focus player** tile to try D-pad navigation in the YouTube controls.
5. Select **Phone test tone** on TV. Confirm the YouTube area clears, the 30-second Media3 tone remains playable, and the phone controls still work. Reload the YouTube ID to confirm both source directions.
6. Try a known embeddable, genuine karaoke video chosen with permission for embedding. This proof does not certify any video as karaoke or grant rights beyond YouTube's permitted player path. Record the exact video ID, device model, WebView version, observed picture and sound, and any player error code.

## Remaining limits and provider rules

The player viewport meets the [YouTube minimum size and player requirements](https://developers.google.com/youtube/terms/required-minimum-functionality) on this AVD; a 480 × 270 CSS pixel 16:9 area is recommended where available. The TV does not cover the iframe with custom controls or suppress branding or ads. The [player parameters](https://developers.google.com/youtube/player_parameters) and playback behavior remain subject to YouTube availability, embedding permission, network access and autoplay policy. The official API does not provide karaoke classification or synchronized lyrics for this proof. No full catalog, YouTube search, queue automation or media extraction was added.

**Follow-up:** [YT-01.1](30-YOUTUBE-WEBVIEW-RENDERING-DIAGNOSIS.md) verified picture and user-confirmed sound on a visible TV emulator. Physical TV, TV remote navigation, and a verified embeddable karaoke video remain separate gates.
