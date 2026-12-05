# 23 — Phase 1B karaoke source validation

**Date:** 2026-11-17 (Asia/Shanghai). **Result:** The additional Commons instrumental is individually rights-checked and supports bounded HTTP ranges, but K-OKE Media3 preparation is **BLOCKED** by HTTP 429 on a later range. No online source was certified reliable in this experiment. This historical report follows [the initial Commons proof](22-COMMONS-MEDIA3-PROOF.md) and [ADR-008](adr/ADR-008-online-first-karaoke-providers.md); [ADR-009](adr/ADR-009-phone-library-tv-playback.md) later changed primary storage and queue ownership. No catalog, search, queue, or mobile feature was added during Phase 1B.

## 429 investigation

| Question | Evidence and conclusion |
| --- | --- |
| Exact endpoint | The Commons `imageinfo` API at `https://commons.wikimedia.org/w/api.php` returned metadata successfully. The old file's direct original URL was `https://upload.wikimedia.org/wikipedia/commons/e/e3/%28KARAOKE%29_-_D%C3%89JATE_LLEVAR_-_iLeoVlogs_y_DalasReview.ogg?utm_source=commons.wikimedia.org&utm_campaign=imageinfo&utm_content=original`. A prior direct `curl` request to this URL received HTTP 429. Media3's stack reported 429 from `DefaultHttpDataSource.open` for the same source route. |
| Redirects | The direct `curl` request did not use redirect following and received 429 from the upload URL, so that result occurred before any followed redirect. Media3's final URL on error was not logged; a hidden redirect in its attempt cannot be excluded. The new file's HEAD and range checks used `--max-redirs 0` and returned 200/206 directly, without `Location`. |
| Headers | Metadata requests send `Accept: application/json` and a descriptive `K-OKE-TV-Prototype/0.5` User-Agent. Media3 sends that User-Agent and uses Android's `DefaultHttpDataSource`, which sets `Accept-Encoding: identity` for a normal `DataSpec`. There is no authentication header for public Commons media. The current User-Agent lacks operator contact information; [Wikimedia's policy](https://foundation.wikimedia.org/wiki/Policy:Wikimedia_Foundation_User-Agent_Policy/en) requests it for ongoing automated clients. No contact was invented for this prototype. |
| Range construction | `CommonsRangeDataSource` creates a `DataSpec` with exact position and 256 KiB length, validates `Content-Range`, and opens the next window only after the prior window is read. [Media3 derives the HTTP `Range` header from `DataSpec.position` and `length`](https://developer.android.com/reference/androidx/media3/datasource/DataSpec). A direct request for the new file with `Range: bytes=0-262143` returned 206 and `Content-Range: bytes 0-262143/1148202`. The failed next window is **inferred from code** to request `bytes=262144-524287`; that request header was not packet-captured. |
| Rate information | The prior unbounded old-file response contained `Retry-After: 600`. Successful new-file responses had `X-RateLimit-Limit: 600000, 600000;w=60`, `X-RateLimit-Remaining: 599999`, and `X-RateLimit-Reset: 32`; these headers do not explain the separate 429. Retry headers for the new file's Media3 429 were not captured. The app treats 429 as non-retryable. |
| Scope of failure | The old file failed on its first Media3 fetch. The new file supplied at least the first window to Media3, then returned 429 when the Ogg extractor read another window. This affects at least two original files on `upload.wikimedia.org`; it is not proven to be a universal Commons outage, a particular file's rights issue, or a known numeric quota. The provider's exact throttling rule is **not established**. No further requests to the throttled media were made after the new failure. |

## Additional rights-checked instrumental

**Candidate:** [Thoughtness.ogg](https://commons.wikimedia.org/wiki/File:Thoughtness.ogg), an original song made with GarageBand instruments, described and categorized by Commons as instrumental. **Creator:** Kian Moretz (Commons uploader Meecoder). **Source:** own work. **File-specific dedication:** [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/), permitting copying, modification, performance, and commercial use without copyright-license conditions; K-OKE still credits Kian Moretz and Commons. This is not a karaoke version of a known vocal song and has no verified lyric cues. Page metadata supports its instrumental classification, but a human audition was **BLOCKED** by the streaming failure, so absence of vocals was not independently confirmed.

The official `imageinfo` API returned `application/ogg`, 1,148,202 bytes, SHA-1 `eeb6576c9f1ec1667dabca85bb7a5dc385c773b1`, `LicenseShortName=CC0`, and the original URL `https://upload.wikimedia.org/wikipedia/commons/8/89/Thoughtness.ogg?utm_source=commons.wikimedia.org&utm_campaign=imageinfo&utm_content=original`. The TV checks this file's exact title, checksum, size, MIME, license name/URL, HTTPS upload host, and `.ogg` path before opening it. The Commons page shows approximately 46 seconds; Media3 returned no duration because it never reached READY.

| HTTP check on Thoughtness original | Result |
| --- | --- |
| HEAD, no redirect following | **PASS:** 200, `Content-Length: 1148202`, `Accept-Ranges: bytes`, `application/ogg`. |
| GET `bytes=0-4095`, no redirect following | **PASS:** 206, `Content-Range: bytes 0-4095/1148202`, `Content-Length: 4096`. |
| GET `bytes=0-262143`, no redirect following | **PASS:** 206, `Content-Range: bytes 0-262143/1148202`, `Content-Length: 262144`. |
| Subsequent Media3 range | **BLOCKED:** HTTP 429 during Ogg preparation; no repeat attempt. |

Only bounded test responses were read; no complete track or catalog was downloaded into the repository or app storage.

## TV playback and regression results

Android TV emulator: API 36 x86_64, 1920×1080, `emulator-5556` during this run. Phone emulator: `emulator-5554`; serials had swapped from the earlier report and were identified by Leanback feature and display size before testing. No physical TV or phone was available.

| Check | Result | Evidence / limit |
| --- | --- | --- |
| Thoughtness metadata and individual license | **PASS** | Official API and Commons file page. |
| Thoughtness Media3 preparation | **BLOCKED** | `DefaultHttpDataSource.open` returned 429 from `CommonsRangeDataSource.read()` while the Ogg seeker read another range; screen stayed `IDLE`, `0.0 s / 0.0 s`. |
| Actual audible Thoughtness playback | **NOT TESTED** | No READY state; player state alone would not prove sound. |
| Thoughtness Play/Pause, forward/back seek, duration accuracy | **NOT TESTED** | Preparation blocked. |
| Error handling | **PASS** | TV showed `Commons HTTP 429: request limited; wait before retrying`. Screenshot (historical screenshot excluded from public repository). |
| TV debug build | **PASS** | `.\gradlew.bat assembleDebug --console=plain` after the final UI label edit; existing Gradle deprecation warnings remain. |
| Phone-to-TV QR pairing and communication | **PASS** | Existing QR helper paired the two emulators; phone showed connected and host running. The helper now finds ZXing in `GRADLE_USER_HOME` after the SDK/cache migration. |
| Phone generated-tone Media3 preparation | **PASS** | TV reported paused, duration 30 s; phone host counted HTTP 200: 1. |
| Phone Play/Pause and seek; TV local seek | **PASS** | Phone Play showed playing at 5/30 s; phone Pause showed paused. Phone seek, TV +5 s, and phone backward seek produced 3 s, 8 s, then 0 s; host counted HTTP 206: 2. TV screenshot (historical screenshot excluded from public repository). This verifies command/status and range behavior, not audible speaker output. |
| Flutter analysis, tests, mobile debug build | **PASS** | `flutter analyze` clean; five tests passed; `flutter build apk --debug` passed. No mobile source changed. |
| Physical Android TV and audible audio | **BLOCKED** | No device/speaker confirmation in this session. |

The TV home screenshot (historical screenshot excluded from public repository) was captured before the final label was shortened from “Instrumental proof” to “CC0 proof”; playback behavior did not change after that text edit.

## Files changed and limits

- `tv_app/app/src/main/java/com/koke/tv/CommonsKaraokeSource.kt`: two fixed reviewed source descriptions with file-specific license and identity checks; no search provider.
- `tv_app/app/src/main/java/com/koke/tv/MainActivity.kt`: one additional TV proof tile, source-specific attribution, and safe return to the existing phone tone. `CommonsRangeDataSource.kt`, `PairingServer.kt`, the mobile application, and the wire protocol were unchanged.
- `tools/pair-emulators.ps1`: locate the existing ZXing JAR in `GRADLE_USER_HOME`, with the prior user-profile path as fallback.
- This report, a link from doc 22, project status/README/changelog, and emulator screenshots.

The strict 256 KiB range reader is compiled and can begin reading the CC0 original, but the source host did not deliver enough sequential data for Media3 to prepare. The exact 429 rule and redirect path inside Media3 remain unknown. Wikimedia's User-Agent/contact guidance and this observed throttling need resolution before enabling Commons as a production direct-stream provider. No full catalog should be started on the basis of a `HEAD` or single `206` response.

## Recommended next architecture decision

Keep ADR-008. Mark **Commons original-file streaming as an unproven provider route**, and require an end-to-end audible TV test plus provider-compliant request identity and rate behavior before promoting it. If Commons cannot support this use, evaluate a separate free provider only through its authorized player. One candidate is the [official YouTube IFrame player](https://developers.google.com/youtube/iframe_api_reference) for individually verified karaoke videos, with [player identity and WebView rules](https://developers.google.com/youtube/terms/required-minimum-functionality) and current [Data API search quotas](https://developers.google.com/youtube/data/determine_quota_cost). Its Android TV D-pad, embedding availability, content eligibility, and zero-cost project settings are **not verified**. Do not pass YouTube streams to Media3 or extract audio. A new provider decision needs its own proof and approval before catalog work.

For a later human test, launch the built TV APK, select **CC0 proof**, and stop if HTTP 429 appears. If the file reaches READY in a compliant environment, listen to the entire output through actual TV speakers, confirm the absence of vocals, then test Play, Pause, seeks in both directions, and the Media3 duration against the Commons page. Record device build, network, headers, and audible result. No further Commons request was authorized by this report.
