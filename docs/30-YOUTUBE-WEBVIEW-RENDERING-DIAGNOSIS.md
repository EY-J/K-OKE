# YT-01.1 — Android TV YouTube black-player diagnosis

**Status (2026-11-18):** Video picture **PASS** on the visible Android TV emulator after a page-height fix. A user listening to that emulator confirmed audible sound from the sample, so emulator audio is **PASS**. A physical Android TV was not available. This is a player proof, not a verified karaoke catalog entry.

## Root cause and fix

The Compose `AndroidView` measured **1000 × 563 physical pixels**, and the page reported a **500 × 281 CSS pixel** viewport at device-pixel ratio 2. Chrome DevTools inspection of the running WebView showed that `html`, `body`, and the YouTube iframe nonetheless had **0 px computed height**. The original CSS used `height: 100%`; changing it live to `100vh` also computed to 0 px on this AVD. Assigning the measured `window.innerHeight` as an explicit pixel height to `html`, `body`, and the iframe changed the iframe to **500 × 281 CSS pixels**, and actual video frames immediately appeared. The bundled page now applies that sizing on player readiness and viewport resize.

This establishes a zero-height iframe as the cause of the black player in the tested WebView. The emulator's goldfish VP9 decoder did release and recreate output surfaces, and `gfxinfo` reported GPU context timeouts. Those graphics warnings did not prevent visible frames once the iframe had nonzero height. They remain emulator compatibility observations, not the established cause here.

The TV manifest now explicitly enables hardware acceleration on the application and Activity. Runtime logging confirmed `WebView.isHardwareAccelerated=true`, `layerType=0` (no software layer), WebView version `143.0.7499.24`, and a 500 × 281 iframe after the fix. The dark-navy Compose panel neither covered nor shrank the player. The official YouTube controls and branding remained visible when the player controls appeared. No provider stream extraction or ad/control suppression was added.

The emulator pairing helper now checks the exact `Connection: connected` status. Its prior substring check also matched `DISCONNECTED`; the actual emulator pairing result in this report was independently confirmed from the phone UI.

## Files changed

- `tv_app/app/src/main/assets/youtube_player.html` — assign measured pixel height and log iframe size and player errors.
- `tv_app/app/src/main/java/com/koke/tv/YouTubeWebPlayer.kt` — capture bounded WebView console, load errors, version and rendering configuration.
- `tv_app/app/src/main/AndroidManifest.xml` — explicitly enable hardware acceleration.
- `tools/pair-emulators.ps1` — reject a disconnected phone instead of reporting a false pass.
- `docs/29-YOUTUBE-IFRAME-PROOF.md`, this report, `README.md`, `PROJECT_STATUS.md`, and `CHANGELOG.md` — link the new evidence and record the outcome. Two screenshots were added under `docs/screenshots/`.

No mobile application source, pairing protocol, YouTube search, queue or Media3 implementation was changed.

## Diagnostics and provider identity

`YouTubeWebPlayer.kt` now logs local-page console messages, warning/error console messages from the iframe, main/subresource WebView errors and HTTP errors without full request URLs, page completion, WebView version, and attached view size/layer/acceleration. The bundled page logs its iframe bounds and existing `onError` and `onAutoplayBlocked` callbacks. Neither YouTube callback fired in the successful sample run. Logcat did show `web-share` and WebGPU warnings, a CORS error from a YouTube/Google ad-related request, and a failed non-main-frame request to the app-identity host; video frames still appeared. Their presence alone is not evidence of a player failure.

The page continues to use the Android application ID as `loadDataWithBaseURL("https://com.koke.tv/", …)` and the matching `origin` parameter `https://com.koke.tv`. The WebView reported `page finished host=com.koke.tv`, and the IFrame API loaded the sample without a client-identity player error. The exact outgoing HTTP `Referer` header was not independently captured. The source mechanism follows the [YouTube IFrame API](https://developers.google.com/youtube/iframe_api_reference) and [Android WebView base URL contract](https://developer.android.com/reference/android/webkit/WebView#loadDataWithBaseURL).

## Tests and evidence

| Test | Result | Observation |
| --- | --- | --- |
| Visible TV emulator | **PASS** | `Television_1080p`, Android TV API 36, 1920 × 1080, started with `-gpu software`; the official sample `M7lc1UVf-VE` showed changing video frames in the K-OKE player area. Visible emulator capture (historical screenshot excluded from public repository); full TV capture (historical screenshot excluded from public repository). |
| Frame and layout | **PASS** | Fresh fixed APK logged `attached hardwareAccelerated=true layerType=0 size=1000x563` and `KOKE iframe ready size=500x281 visibility=visible dpr=2`. Controls, branding and video were visible. |
| Pause and seek | **PASS on emulator** | Local TV Pause froze the displayed frame at 26.3 s; Seek +5s changed position to 31.3 s and showed a different frame while paused; Play resumed. The existing phone controls had passed in YT-01 and were not rewritten. |
| Original phone test tone | **PASS on emulator** | Switching from YouTube restored the 30-second Media3 tone screen and cleared the YouTube panel. A final tone Play advanced to 5/30 s and the phone host reported HTTP 200. Reloading the same YouTube ID showed frames again. Phone QR pairing and WebSocket session remained connected during these source changes. |
| WebView errors | **PASS for observed run** | No `onError` or `onAutoplayBlocked` event occurred for the sample. Error handlers are present; rejection/autoplay cases were not deliberately triggered. |
| Audible sample playback | **PASS on visible emulator** | Android `media.audio_flinger` associated `com.koke.tv` with an active output track and advancing frames, and `STREAM_MUSIC` was unmuted at 14/15. The user initially reported silence, then confirmed hearing the video's sound while it was playing. The track activity alone was not used as audible proof. |
| Physical Android TV | **NOT TESTED** | `adb devices` showed only the TV and phone emulators. No physical TV result is claimed. |
| TV debug build | **PASS** | `tv_app/gradlew.bat assembleDebug --console=plain` after final HTML fix. |
| Mobile regression | **PASS** | Unchanged phone app: `flutter analyze` found no issues, `flutter test` passed 7 tests, and `flutter build apk --debug` succeeded. |

Android's [emulator graphics documentation](https://developer.android.com/studio/run/emulator-acceleration) distinguishes host and software graphics modes. A visible cold boot with `-gpu auto` did not expose ADB in this run; `-gpu software` booted and displayed the video after the page fix. A first sandboxed launch could not write the AVD snapshot lock; an approved unsandboxed launch resolved that setup issue. These launch failures do not establish a product playback defect.

## Remaining verification

Repeat picture, sound, Pause, and Seek on a physical Android TV device when available. The user confirmed sound on the emulator; physical-device audio is still untested. No YouTube search, queue, catalog, or karaoke eligibility check was added.
