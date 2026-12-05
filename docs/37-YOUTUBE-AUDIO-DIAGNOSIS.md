# YouTube audio investigation — Android TV emulator

**Status (2026-11-19): UNRESOLVED.** TV picture, authenticated phone commands, and the native Media3 tone work in the cases below, but audible YouTube output is not reliable. This is a diagnostic report, not a claim that playback audio is fixed. The physical Xiaomi Mi TV Stick was not connected.

## Environment and method

- Visible Android TV AVD: `Television_1080p`, API 36, `emulator-5554`; Android Emulator 37.2.13.0; Android System WebView 143.0.7499.24. Phone AVD: `emulator-5556`.
- Kept both APKs' application data. Recreated ADB forwards (`TV tcp:18765 -> tcp:8765`, `phone tcp:19000 -> tcp:9000`) and re-paired through the existing camera-free QR helper after TV reboots. TV and phone showed **connected**.
- Compared the generated 30-second Media3 test tone, official YouTube IFrame sample `M7lc1UVf-VE`, and actual karaoke videos (`zF0fItihuAo`, approved Harana Totoy Bibo, and a previously observed filtered result). The owner listened through the PC speakers and reported each audible result. Screen captures establish picture/state only.
- Launched the TV AVD with its default backend, explicit `-audio wasapi`, and explicit `-audio dsound`. The phone AVD and application protocol were not changed. `-audio wasapi` is currently the better *diagnostic* configuration for the native tone, not a YouTube audio fix.

## Findings

| Check | Result | Evidence and limit |
| --- | --- | --- |
| TV WebView surface and YouTube sample picture | PASS | Hardware acceleration enabled in manifest and Activity; attached WebView reported hardware acceleration, layer type `0`, 1000 × 563 physical pixels and 500 × 281 CSS pixels. Captured sample video frames. |
| IFrame playback state, volume, mute | PASS as diagnostics | While sample picture advanced, logs reported state `1` (playing), volume `100`, `isMuted=false`, page `visible`, and no required media gesture. These do **not** prove sound. |
| Android media volume and audio focus | PASS as diagnostics | `STREAM_MUSIC` was 15/15 and unmuted. Chromium requested and received `USAGE_MEDIA` focus; `isMusicActive=true`; AAudio opened and started an output stream. AudioFlinger showed an active 48 kHz stereo track for `com.koke.tv` at 0 dB, not port-muted, with queued frames and no underruns. No focus loss or IFrame error coincided with the silence. |
| Native Media3 tone, default emulator backend | FAIL for audible output | Owner heard no tone during the silent session. Earlier sessions had audible tone, so output is intermittent. |
| Native Media3 tone, DirectSound | FAIL for audible output | Owner heard no tone despite TV reporting playback. |
| Official YouTube sample, DirectSound | FAIL for audible output | Actual video frames rendered; owner heard no speech. |
| Native Media3 tone, WASAPI | PASS for audible output in two checks | Owner heard the generated tone, including after the final TV AVD restart and QR re-pair. |
| Official YouTube sample, WASAPI | FAIL for audible output | Video frames and captions rendered; owner heard no speech. Clicking the visible emulator window to restore focus did not restore sound. Pausing and resuming with the official YouTube player controls also remained silent. |
| Approved Harana karaoke, WASAPI | FAIL for audible output in this session | Picture and timed lyrics rendered; owner reported silence and no Windows Volume Mixer meter activity. Earlier emulator sessions did have owner-confirmed audible Harana playback, as recorded in the pilot report. |
| Automatically filtered karaoke result | FAIL for audible output in this session | Phone Play Now sent the selected video and TV rendered it; owner reported silence. This is not a fresh live Data API search: the installed phone APK has no configured key. |
| Physical TV audio | BLOCKED | No physical TV is connected over ADB. |

The owner also observed that audio sometimes disappears after switching away from the emulator window. A controlled repeat with the TV window focused remained silent; focus is therefore a possible trigger, not a confirmed root cause. Windows Volume Mixer showed the emulator at the intended output and volume, but no meter movement during silent karaoke playback. Other Windows apps remained audible.

Logcat contained a YouTube iframe WebGPU warning and a redacted CORS fetch error while video continued. No IFrame `onError` or `onAutoplayBlocked` was emitted for the sample. These messages are not established causes of the missing sound. The native-tone failures show that at least one silent mode exists below the YouTube player; the WASAPI native/YouTube difference also leaves a WebView or Chromium audio-route issue possible. **The exact failure boundary is unconfirmed.**

## Changes and build checks

- `tv_app/app/src/main/assets/youtube_player.html`: reports IFrame state, volume, mute and page visibility on ready/state/command transitions and every 10 seconds. Playback behavior and official IFrame API remain unchanged.
- `tv_app/app/src/main/java/com/koke/tv/YouTubeWebPlayer.kt`: validates these diagnostic events and logs them with Android music volume/mute/activity and the WebView gesture setting. Existing YouTube error, autoplay, and console reporting remains. No tokens, keys or full URLs are logged.
- No mobile source, Media3 playback path, pairing server, WebSocket protocol, search, catalog, or queue source changed.
- TV `assembleDebug`: **PASS**; updated TV APK installed with `adb install -r`, without clearing data.
- `flutter analyze`: **PASS**. `flutter test`: **PASS, 48 tests**. Mobile APK was not rebuilt because mobile source was unchanged.
- QR pairing helper: **PASS** after the final WASAPI restart. ADB forwards are present and both UIs showed connected.

Screenshots: audible native tone UI (historical screenshot excluded from public repository) and silent sample video frame (historical screenshot excluded from public repository). Audible status comes from the owner's listening report, not from these images.

## Regression gate

| Behavior | Result |
| --- | --- |
| Phone/TV QR pairing and authenticated connection after AVD restart | PASS: existing helper completed and both UIs showed connected. |
| Native tone after restart with WASAPI | PASS: owner heard it. |
| TV local Play/Pause and +5-second seek controls | PASS for displayed state/timer on a later IFrame video; audible continuity cannot pass while output is silent. |
| Phone Play Now and approved song selection | PASS for command acceptance and picture; FAIL for audible backing in this session. |
| Phone Pause/Seek with audio preserved | NOT VERIFIED in this run; audible preservation is blocked by baseline silence. |
| Next song and switching videos with audio preserved | NOT VERIFIED; baseline silence prevents an audio pass. |
| Reconnection and application/AVD restart with YouTube audio | FAIL for audio: pairing recovered, but the official sample stayed silent. |
| Physical Xiaomi TV playback | BLOCKED: no device connected. |
## Remaining work

The permanent audio fix is **BLOCKED by an unconfirmed root cause**. Changing application volume, forcing repeated unmute, or taking audio focus away from Chromium would be speculative and could break working playback. The next useful discriminator is a physical Android TV playback test using the same TV debug APK and a directly connected TV speaker/HDMI output. Record the same tone, official sample, and approved karaoke results with human listening confirmation. If physical TV audio works, isolate this emulator/Windows audio path; if it fails too, capture device AudioFlinger, WebView and audio-policy logs while comparing the native and IFrame streams. Do not mark YouTube audio production-ready until audible playback, pause/resume, seek, switching videos, reconnection, and app restart pass on the target TV.

### Recheck steps

1. Keep the TV emulator visible. If restarting it, use the existing `Television_1080p` AVD with `-audio wasapi`, preserve its data, restore the two ADB forwards, and run `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\pair-emulators.ps1 -TvSerial emulator-5554 -PhoneSerial emulator-5556`.
2. On the paired TV, choose **Phone test tone**, then **Play / Pause**. Listen through the intended PC speakers; note the Windows Volume Mixer meter. A playing timer alone is insufficient.
3. In the paired debug phone, use **YouTube Player Test** with `M7lc1UVf-VE`. Listen during the speaking section after visible video appears. Check `adb -s emulator-5554 logcat -d -s KokeYouTubeWebView:I` for IFrame volume, mute, state, visibility, Android stream, and any errors. Do not paste pairing offers or API keys into reports.
4. Use the public phone songbook to play approved `0001` (Harana `zF0fItihuAo`), then listen to its backing track. This is independent of the unavailable live Data API key.

## Later emulator recovery check (2026-11-19)

In a later session, the same TV AVD was still using `-audio wasapi`. The installed Android System WebView reported version 157.0.8103.50. While "Yellow - Acoustic karaoke" (`n-v2JEkEIJ0`) was silent, the IFrame diagnostic reported state `1`, volume `100`, unmuted, visible, and an active Android music stream. Android music volume initially read 11/15. The `cmd media_session volume --set 15` attempt did not persist; remote volume-up key events raised the reported volume to 15/15. Yellow remained silent immediately afterward, so volume alone was not a demonstrated fix.

The owner then heard the TV's generated 30-second Media3 tone. After loading the official YouTube sample `M7lc1UVf-VE` through the existing debug phone test control, the owner heard its speech. Reloading Yellow through the same control restored its audible karaoke backing track, as confirmed by the owner. These observations establish audible playback for this emulator session, but do not isolate which transition restored the YouTube audio route. A later volume query read 10/15 while the IFrame continued to report playing and unmuted; the final volume setting should not be described as fixed at 15/15.

No application source or APK changed during this recovery check. The diagnostic phone control was used to reload Yellow, so this is not a new public-songbook or queue regression pass. The intermittent audio issue and physical-TV test remain open.
