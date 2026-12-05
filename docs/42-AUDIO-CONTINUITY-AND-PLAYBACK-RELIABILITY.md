# Phase 6.1 — audio continuity and playback reliability

**Status (2026-11-20): BLOCKED.** The emulator produced intermittent silence. A permanent application fix has not been identified or verified. The owner heard the independent Media3 test tone in one session while YouTube karaoke and Google's own IFrame sample were silent. Earlier in the same investigation, both the tone and YouTube were silent. No player or phone source was changed on the strength of ambiguous evidence.

## Scope and method

TV `emulator-5554` and phone `emulator-5556` ran the Phase 6 APKs, paired through the saved authenticated session. TV AVD `Television_1080p` used its existing WASAPI audio backend and `swiftshader_indirect` graphics. Android music volume was 12/15 and the Windows output was the owner's PC speakers. The phone sent the three previously approved karaoke IDs through the existing public Play Now path; the debug-only raw-ID input was used for Google's official IFrame sample. A visible video frame, IFrame state, duration, volume, mute, Android audio focus, AudioFlinger track, and the owner's direct listening report were recorded separately. A reported `playing` state never counted as audible proof.

The TV was restarted with the same emulator audio backend without wiping data. A first emulator relaunch exited before boot; the second completed. ADB forwarding was restored, and the phone resumed the saved pairing after tapping its Retry button. A separate TV application force-stop/relaunch was also tested without clearing data. No physical Android TV was connected.

## Baseline implementation

`youtube_player.html` keeps one `YT.Player`, changes videos with `loadVideoById`, and reports `getVolume()`, `isMuted()`, state, and visibility. `YouTubeWebPlayer.kt` owns one hardware-accelerated WebView and forwards IFrame events. `MainActivity.kt` uses the same player for loads and automatic transitions; it calls WebView `onPause`/`onResume` with Activity lifecycle, and Phase 6 may reload a video after TV process death. PairingServer does not handle audio. The [prior audio investigation](37-YOUTUBE-AUDIO-DIAGNOSIS.md) observed silence even with IFrame volume 100, unmuted state, Android music volume 15/15, Chromium audio focus, and an active AudioFlinger track. It also observed intermittent silence of the independent Media3 test tone. Those findings do not yet isolate a cause in K-OKE or the emulator/Windows output path.

## Observed results

| Sequence | Picture/state | Owner's audio observation | Interpretation |
| --- | --- | --- | --- |
| Totoy Bibo individually, before AVD restart | Visible lyric frames, 249.4 s duration, IFrame playing | **Silent** | Initial baseline failure. Screen (historical screenshot excluded from public repository). |
| Independent 30 s Media3 phone test tone immediately after silent Totoy | TV reported playing | **Silent** | Failure was not limited to the YouTube IFrame in this session. |
| Totoy after TV AVD restart and saved-session recovery | Visible video, resumed near 3:14 | **Audible** | Rebooting the emulator restored this video temporarily; it does not prove a durable fix. |
| Zombie individually after audible Totoy | Visible video, 331.8 s duration, IFrame playing | **Silent**; Windows Volume Mixer had no moving Android Emulator meter | Same TV AVD and app, different video. Screen (historical screenshot excluded from public repository). |
| Zombie after TV app force-stop/relaunch | Visible video, resumed near 1:57 | **Audible** | Recreating the app/WebView restored this case only. |
| Bahay Kubo individually after audible Zombie | Visible video, 112.2 s duration, IFrame playing | **Silent** | Subsequent load failed audibly again. |
| Bahay Kubo after TV app force-stop/relaunch | Visible video, resumed near 0:49 | **Silent** | App/WebView recreation is not a reliable remedy. |
| Independent Media3 tone after silent Bahay Kubo | TV reported playing | **Audible** | Native audio worked while the YouTube path had failed. |
| Bahay Kubo reloaded after audible tone | Visible video, IFrame playing | **Silent** | Native tone did not restore YouTube audio. Screen (historical screenshot excluded from public repository). |
| Official IFrame sample `M7lc1UVf-VE` after silent Bahay | Visible frame, 1343.7 s duration, IFrame playing | **Silent** | Failure was not specific to a karaoke upload. Screen (historical screenshot excluded from public repository). |

The preceding [Phase 6 report](41-CONNECTION-RELIABILITY-AND-SESSION-RECOVERY.md) also records a natural three-song queue after restart: Totoy audible, Zombie and Bahay silent. That run passed order/state advancement but **failed** audible three-song acceptance. A new full three-song run after a confirmed fix has not occurred. Phone restart, temporary WebSocket loss, Play Now, Next, Replay, Pause/Resume, and automatic transitions were not each retested for audible continuity in Phase 6.1.

## Diagnostics and cause assessment

The official IFrame reported volume 100, `isMuted() = false`, `playing`, and `visibility = visible` during silent videos. Android music volume was 12/15, the stream was unmuted, `mediaPlaybackRequiresUserGesture = false`, the WebView was hardware accelerated with layer type 0, and Chromium held `USAGE_MEDIA` audio focus. AudioFlinger showed an active 48 kHz stereo track associated with the TV process, with frames queued and neither port nor internal mute enabled. These measurements establish that playback progressed into Android's audio stack; they do **not** establish that the rendered samples were nonzero or reached Windows speakers. Logcat did not show a decisive IFrame error, decoder failure, or audio-focus loss for the silent sample. The owner's Windows Volume Mixer observation likewise showed no output meter activity during silent Zombie.

There are at least two observed failure patterns: (1) both native Media3 and YouTube silent until the TV AVD restarted, and (2) native tone audible while multiple YouTube videos remained silent. A TV application restart restored Zombie but did not restore Bahay. The evidence therefore does **not** support a single confirmed cause such as K-OKE's mute setting, automatic transition timing, audio focus, or one faulty video. The emulator/Windows audio route and WebView/Chromium media path remain suspects. Forcing system volume, repeatedly unmuting a player already reporting unmuted, or recreating WebView on every load would be speculative and could disrupt working playback or user volume preferences.

The [YouTube IFrame API](https://developers.google.com/youtube/iframe_api_reference) exposes `getVolume`, `isMuted`, state, and load controls, but no signal-level measurement. [Android audio focus](https://developer.android.com/media/optimize/audio-focus) governs competing playback, and [WebView lifecycle](https://developer.android.com/reference/android/webkit/WebView) supports pause/resume; neither API proves the host's audible output. The current implementation uses the official IFrame player and its standard controls, and leaves the paired phone protocol and queue untouched.

## Validation and changes

The screens above are visual evidence only; the audio results are the owner's explicit live confirmations. `flutter analyze --no-pub` passed with no issues, including a rerun after the test change. The first full test run failed because `queue_persistence_test.dart` disposed its controller as soon as the next entry appeared, before its asynchronous send finished. The test now waits for `isSendingVideo` to become false. Its isolated rerun passed, and the full `flutter test --no-pub -r compact` suite passed **69/69**. `dart format --output=none --set-exit-if-changed test/queue_persistence_test.dart` passed with no change.

The Android TV `:app:assembleDebug --offline --quiet` build passed. `tools/build-mobile-with-youtube.ps1` built the mobile debug APK using the existing Git-ignored configuration without printing the key. `adb install -r` succeeded for both APKs on TV `emulator-5554` and phone `emulator-5556`; no uninstall or data clear was used. ADB forwards were restored. The TV required explicit `am start -n com.koke.tv/.MainActivity` because `monkey -p com.koke.tv` found no launchable activity. Screenshots after installation showed both devices **connected**, the phone's queue empty, and its persisted last-completed Bahay Kubo entry. The installs establish packaging and preserved pairing, **not** audible playback after installation.

No application source or YouTube player behavior was changed. Created this report and four screenshots; changed only the queue persistence test's asynchronous wait; updated README, PROJECT_STATUS, and CHANGELOG. The local YouTube key was not displayed or modified. Existing pairing, queue, approval history, and app data were preserved.

## Remaining work

1. Reproduce on the physical Xiaomi TV stick with its actual speaker/output path, including all three approved songs individually and as a natural queue. Record model, OS, picture, sound, and logcat. That device is not currently connected, so physical compatibility remains **NOT TESTED**.
2. If the physical device is audible through transitions, treat the emulator's audio output as a test-environment blocker and diagnose the AVD/Windows backend separately. Keep human listening as the acceptance gate.
3. If the physical device also becomes silent while the native tone works, compare WebView/Chromium version, audio tracks, focus events, and lifecycle around a silent transition before making a narrow player change. Verify the same case audibly before and after the change, then repeat the three-song run after phone and TV restarts.

**Phase 6.1 audible continuity acceptance remains BLOCKED.**

## Follow-up on 2026-11-21: emulator restart and audible transition

The owner asked to retry after the prior silent session. Before restarting, a new live-search karaoke result, Narda (`uJV0avAF_FU`), displayed video but was **silent** by owner report. A temporary read-only Chrome DevTools connection confirmed an official IFrame state of `playing`, volume 100, unmuted, visible, and 500 × 281 CSS pixels. Chromium reported an Opus audio track and decoder for a newly loaded video. Briefly changing the IFrame volume from 100 to 99 and back did **not** restore audible Narda. This result does not prove that the source lacked audio; the same video became audible after reboot. The DevTools diagnostic script and its temporary forwarded port were removed after the test.

Both existing emulators were then restarted without clearing app data. The TV relaunched as `Television_1080p`, port 5554, WASAPI audio, `swiftshader_indirect` graphics, and no snapshot load. The phone relaunched as `Medium_Phone`, port 5556, host graphics, and no snapshot load. The phone AVD hung during shutdown and its first app launch stalled on the Flutter splash screen amid Android system app ANRs and heavy disk I/O; a phone app force-stop/relaunch completed startup. The authenticated saved pairing recovered without a QR scan. ADB forwards `tcp:18765 → 8765` and `tcp:19000 → 9000` were restored. No APK was rebuilt or installed during this follow-up.

| Fresh-session step | Picture and queue evidence | Owner's sound check |
| --- | --- | --- |
| Narda resumed after both AVDs restarted | Correct video, karaoke lyric frames, phone/TV connected; TV screen (historical screenshot excluded from public repository) | **Audible** |
| Phone Next from Narda to approved Zombie `aS2mCY0o12k` | Correct Zombie ID, 331.8 s duration, visible frames; TV screen (historical screenshot excluded from public repository) | **Audible** |
| Zombie ended naturally with approved Bahay Kubo `gKQSNuRQZJ0` upcoming | Phone queue advanced once; Bahay began with 112.2 s duration and timed lyric frames; TV screen (historical screenshot excluded from public repository) | **Audible** |

This proves one audible manual Next and one audible automatic transition on the existing APKs. It does **not** prove a permanent application fix or that emulator update lag is the sole cause. Silence was observed before Phase 6 in the earlier [audio report](37-YOUTUBE-AUDIO-DIAGNOSIS.md); Phase 4.1 also had an audible three-song run with the existing IFrame approach. Phase 6 added TV lifecycle and recovery handling, but the earlier failures and this successful unchanged-code run do not establish a Phase 6 audio regression. AVD/Windows media instability is plausible, especially given the stuck phone boot, but remains an inference. Physical TV and repeated restart/transition endurance tests remain open. No player source or system volume was changed.
