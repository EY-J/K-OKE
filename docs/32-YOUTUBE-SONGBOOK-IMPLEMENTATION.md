# YT-02 — YouTube Songbook and initial phone queue

**Historical YT-02 report.** [ADR-011](adr/ADR-011-karaoke-only-catalog.md) and the [Phase 1 catalog foundation](33-KARAOKE-CATALOG-FOUNDATION.md) supersede its unrestricted candidate display and candidate-to-queue flow. Current public search shows only independently approved catalog entries, queue/Play Now recheck eligibility, and the arbitrary-ID diagnostic is debug-only. The test results below describe the earlier YT-02 milestone, not the current catalog build.

**Status (2026-11-18): IMPLEMENTED, LIVE SEARCH BLOCKED BY MISSING API KEY.** This milestone adds user-initiated YouTube Data API search and a session-memory phone queue under [ADR-009](adr/ADR-009-phone-library-tv-playback.md) and [ADR-010](adr/ADR-010-official-youtube-iframe-tv.md). The TV's existing official IFrame player and protocol-v1 `youtube.load` remain the playback route. The user confirmed that no API key is configured, so no real YouTube search result or result-to-TV playback is claimed.

## Requirements and boundaries

- Search only on explicit button or keyboard action, with `search.list` `part=snippet`, `type=video`, `videoEmbeddable=true`, `maxResults=10`, `regionCode=PH`, `safeSearch=moderate`, `order=relevance`, and the user's query. No pagination or background search.
- Preserve the API's video ID, title, description, channel title and preferred high/medium thumbnail. Search metadata is a candidate list, not proof that an item is actual karaoke or that the IFrame player will accept it at playback time.
- Keep selected queue entries and Now Playing state only in phone memory. Add does not start playback; Play Now and queue Play send the existing authenticated `youtube.load` and await its acknowledgment. No TV queue copy or automatic advancement.
- Keep the API key out of source, logs and repository files. The Android build uses `--dart-define=YOUTUBE_API_KEY=...`; Android-restricted requests include runtime package and signing-certificate identity headers.
- Preserve QR pairing, reconnection, phone-hosted test tone, Media3, manual YT-01 input and TV layout. No media downloading, extraction, ads/controls changes, search storage, or protocol version change.

## Implementation

### Files changed

Created: `mobile_app/lib/songbook/youtube_result.dart`, `youtube_search_api.dart`, `session_queue.dart`, `songbook_controller.dart`, `songbook_section.dart`; `mobile_app/test/youtube_search_api_test.dart`, `songbook_queue_test.dart`, `songbook_section_test.dart`; this report; `docs/screenshots/yt02-keyless-songbook.png` and `docs/screenshots/yt02-yt01-regression.png`.

Modified: `mobile_app/lib/main.dart`, `mobile_app/android/app/src/main/kotlin/com/koke/mobile/MainActivity.kt`, `mobile_app/test/widget_test.dart`, `README.md`, `PROJECT_STATUS.md`, and `CHANGELOG.md`. No TV source or WebSocket protocol file changed.

`YouTubeSearchApi` calls only the documented `search.list` endpoint after a button tap or keyboard Search. It requests one page of at most 10 PH-region embeddable videos, with moderate SafeSearch and relevance ordering. It waits up to eight seconds for each network stage; one bounded retry is used for a transient timeout, socket failure or HTTP 5xx. It does not automatically retry quota/429 or invalid-key errors. Errors have distinct messages for missing key, Android identity, key/access denial, quota, network, timeout, invalid response and other HTTP status. The request key is never printed by app code.

`YouTubeResult` preserves the API's title, description, channel title, video ID and high/medium/default HTTPS thumbnail preference. Invalid or missing video IDs are skipped; missing thumbnails use a UI placeholder. The search list is in memory only. The search filter identifies embeddable YouTube videos, **not verified karaoke recordings**. The UI labels them candidates and asks the user to review them before adding or playing. Search metadata and an acknowledgement are not proof that a specific video is eligible or plays on a TV.

`SessionSongQueue` is phone-only memory. It stores unique entry ID, video ID, original title/channel/thumbnail and UTC insertion time. Existing video IDs are not inserted a second time while queued; removal permits re-addition. The displayed position is the current list order. Adding does not start playback, and there is no automatic advancement or TV queue copy. Play Now from a result and Play from an entry both use `KokeConnection.loadYouTube`; Now Playing changes only after the existing authenticated command acknowledgement. TV playback state and errors still come from the existing connection.

The Android `MainActivity` exposes its **runtime** package ID and installed signing certificate SHA-1 over one Flutter method channel. The HTTP request sends both `X-Android-Package` and `X-Android-Cert`, matching the Android app restriction. The current Android package is `com.koke.mobile`; the built debug APK's SHA-1 is `99:80:94:3F:6E:F7:9F:7B:26:57:D2:45:42:2B:27:DD:ED:0E:8B:39` (confirmed with `apksigner verify --print-certs`). Release signing has a different fingerprint and must be registered separately. Android app restrictions reduce accidental key misuse but are not strong secret protection; monitor quota and rotate a leaked key.

## Free Google Cloud configuration

1. In a Google Cloud project, enable **YouTube Data API v3** and create an API key. Restrict the key's **API restrictions** to YouTube Data API v3.
2. Set **Application restrictions** to **Android apps**. Add `com.koke.mobile` with the SHA-1 above for this exact debug signer. For another developer's debug build or a release build, read that APK's actual signer with `apksigner verify --print-certs` and register the corresponding package/fingerprint pair. The app supplies the required Android identity headers at runtime.
3. From `mobile_app/`, run `flutter build apk --debug --dart-define=YOUTUBE_API_KEY=YOUR_KEY`, then `adb -s emulator-5556 install -r build\app\outputs\flutter-apk\app-debug.apk`. Keep the real key out of source, repository files, screenshots and shared logs. A build without the define still works and shows a configuration message on Search.

The [official search reference](https://developers.google.com/youtube/data/reference/rest/v3/search/list) specifies the filter and currently lists a default **100 search calls per day**, at one unit per search in its Search Queries bucket; check the project's actual quota in Cloud Console because limits can change. [Google Cloud's API key guide](https://docs.cloud.google.com/docs/authentication/api-keys#android_apps) requires the Android package and certificate headers. This milestone adds no paid API or hosting service. An iOS-restricted key needs separate bundle-ID configuration and request handling; iOS live search is not implemented or verified here.

## Test results

| Test | Result | Evidence and limit |
| --- | --- | --- |
| Flutter analysis | **PASS** | `flutter analyze`: no issues. |
| Flutter tests | **PASS** | 17 tests total, including original host/pairing/URL tests; new parsing, missing ID/thumbnail/empty/invalid response, missing key, request parameter/header, HTTP key/quota/error, queue insertion/removal/order/duplicate, acknowledgement-gated Play Now, queued Play and widget result-to-queue tests. API requests in tests went to a local fixture server only. |
| Mobile debug build without key | **PASS** | `flutter build apk --debug`; installed with `adb install -r` on phone emulator. The APK does not include a real YouTube key. |
| TV debug build | **PASS** | Unchanged `tv_app/gradlew.bat assembleDebug --console=plain`; all tasks up to date. No TV source changed. |
| Keyless Songbook UI | **PASS on phone emulator** | Search for `OPM karaoke` displayed the clear missing-key message and did not produce results. Phone capture (historical screenshot excluded from public repository). |
| Existing QR pairing and YT-01 playback | **PASS for observed emulator picture/control path** | Updated phone APK paired with unchanged TV APK using the current QR flow. The manual YT-01 test sent `M7lc1UVf-VE`; TV displayed that exact ID, playback status and actual video frames. TV capture (historical screenshot excluded from public repository). Audio was not independently rechecked in this YT-02 run; [YT-01.1](30-YOUTUBE-WEBVIEW-RENDERING-DIAGNOSIS.md) records prior user-confirmed emulator sound. |
| Live Data API search and result-to-TV playback | **BLOCKED** | No configured API key; no real response, karaoke result, queue entry from a live result, or exact-result TV playback was observed. |
| Physical Android TV | **NOT TESTED** | ADB listed only the two emulators; see [YT-01.2](31-YOUTUBE-PHYSICAL-TV-VERIFICATION.md). |

## Manual end-to-end test after configuring a key

1. Build/install the key-configured phone APK above. Start the TV emulator and phone emulator. From the repository root, run `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\emulator-bridge.ps1 -TvSerial emulator-5554 -PhoneSerial emulator-5556`. Launch both apps with the TV showing a fresh full-size **Pair your phone** QR screen and the phone scrolled to its top, then run `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\pair-emulators.ps1 -TvSerial emulator-5554 -PhoneSerial emulator-5556`. Confirm both show connected. The helper is an emulator-only QR input fallback; for a physical phone, use **Scan TV QR** with its camera and a reachable TV LAN address, without the bridge.
2. In **K-OKE SONGBOOK**, enter a title or artist plus `karaoke` and press **SEARCH YOUTUBE KARAOKE** (or the keyboard Search action). Inspect the real result's original title, channel, thumbnail and video ID. Confirm it is an actual karaoke/minus-one/instrumental video rather than assuming search metadata proves this. The results are limited to the first 10; there is no pagination.
3. Tap **Add to Queue**. Confirm the numbered phone queue entry appears without TV playback. A second tap must not add another copy. Tap **Play** on that entry or **Play Now** on a result. Confirm the phone receives the command acknowledgement, TV displays that exact ID, and a person sees and hears the selected video through the official player. Check the TV's actual player/error state; an accepted command alone is insufficient. Try phone Play/Pause/Seek and the manual YT-01 input again.
4. Remove an entry and confirm positions update. Restart the phone app and confirm the session queue is cleared, as designed. If a result refuses embedding or is region-restricted, record its ID and the TV error; do not download or extract the stream.

## Limitations and next gate

Live search, Android-restricted key acceptance, real karaoke-result selection and exact-result TV playback remain unverified until a restricted free key is provided locally. Android native certificate retrieval is compiled but not exercised by the keyless search, although local HTTP tests verified the Dart request headers. YouTube `videoEmbeddable=true` can change or still fail in the IFrame player; result metadata alone cannot certify karaoke content. No persistent queue, singer assignment, automatic queue advance, provider-wide catalog, lyrics, iOS key integration, or physical TV compatibility is claimed. Complete the manual end-to-end test before treating YT-02's definition of done as achieved.
