# 22 — Wikimedia Commons to TV Media3 proof

**Date:** 2026-11-17 (Asia/Shanghai). **Status:** Implemented, source playback blocked by Wikimedia HTTP 429. **Scope:** one reviewed Commons karaoke candidate connected to the existing TV Media3 player. This is not a catalog, provider framework, or physical-device certification. [ADR-008](adr/ADR-008-online-first-karaoke-providers.md) governed this experiment at the time; [ADR-009](adr/ADR-009-phone-library-tv-playback.md) now governs primary playback architecture without deleting this proof.

The follow-up [Phase 1B source validation](23-PHASE-1B-SOURCE-VALIDATION.md) tests a separate CC0 instrumental, pinpoints the later range failure, and records current pairing/test-tone regression results.

## Source, rights, and attribution

- **Track:** [(KARAOKE) - DÉJATE LLEVAR - iLeoVlogs y DalasReview.ogg](https://commons.wikimedia.org/wiki/File:%28KARAOKE%29_-_D%C3%89JATE_LLEVAR_-_iLeoVlogs_y_DalasReview.ogg). The Commons description calls it a karaoke version with some backing vocals; a human audition is still needed to confirm the desired karaoke mix.
- **Creators/credits:** iLeoVlogs and Dalas Review; Christian Villanueva (musical producer, additional voices); Kaos Producción (musical base), as recorded on the file page. K-OKE streams the original without modification.
- **License for this file:** [Creative Commons Attribution-ShareAlike 3.0 Unported](https://creativecommons.org/licenses/by-sa/3.0/). Commons records a 2017 source-license review. Do not infer this license for other files.
- **Reviewed identity:** `application/ogg`, 8,570,728 bytes, SHA-1 `0d91f2ab11bb95c689b47d215ac0287d53f70ca6`; the file page reports 167.4086 seconds. No timed lyrics were verified.

The TV resolves the current original URL with Commons `action=query&prop=imageinfo&iiprop=url|mime|size|sha1|extmetadata`. It checks the exact file title, SHA-1, size, MIME type, license name/URL, HTTPS scheme, and upload host before giving Media3 the original source URL. A mismatch stops playback. Media stays on Commons; no complete song is written to K-OKE storage. The Phase 0.5C phone host and original tone remain available.

## Method and environment

The source was checked with Commons metadata and direct HTTP `HEAD` and bounded `GET` requests. The TV debug APK was built and installed on the API 36 x86_64 Android TV emulator (`emulator-5554`, 1920×1080). The Commons tile initiates metadata resolution and Media3 preparation. A separate earlier Android `MediaPlayer` harness result is described in [the Phase 1 audit](21-PHASE-1-IMPLEMENTATION-AUDIT.md); it is not evidence that K-OKE Media3 played audibly.

The initial Media3 request was unbounded. Wikimedia returned HTTP 429 and `Retry-After: 600` for an unbounded direct-file request; a bounded `bytes=0-4095` request returned HTTP 206 with `Content-Range: bytes 0-4095/8570728`, `Content-Length: 4096`, and `Accept-Ranges: bytes`. A `HEAD` request returned 200, the same total size, and `Accept-Ranges: bytes`. Further uncached bounded requests during the retry period also received 429. The app now uses a Media3 data source that requests bounded 256 KiB windows and forwards the stream without a media file cache. It validates every returned `Content-Range`; a missing or wrong range stops playback. One controlled Media3 retry after the stated 600-second interval still received HTTP 429 on its first bounded window. No further Commons requests were made. The final APK also configures Media3 to treat HTTP 429 as non-retryable; this final policy change compiled but was not exercised against Commons again.

## Results

| Check | Result | Evidence / limit |
| --- | --- | --- |
| Commons metadata, file identity, and file-specific license | PASS | Official `imageinfo` response; exact title, MIME, size, SHA-1, and CC BY-SA 3.0 fields checked. |
| Source `HEAD` and bounded range | PASS | `HEAD 200`; bounded 4 KiB `GET 206` with correct length/range. |
| Unbounded source request | FAIL | Wikimedia returned `429` and `Retry-After: 600`; the proof now requests bounded windows. |
| TV debug APK build and emulator install/launch | PASS | Gradle `assembleDebug`; installed on API 36 TV AVD, QR and new Commons tile visible. |
| Media3 original-file preparation | BLOCKED | Initial unbounded request and one bounded-window retry after the provider wait both returned HTTP 429. No READY state. |
| Actual audible playback | NOT TESTED | Media3 state alone is insufficient; human speaker/HDMI confirmation required. |
| Play / pause / seek over Commons media | NOT TESTED | Requires successful Media3 preparation and range responses. Existing phone-tone controls passed in Phase 0.5C; this source is separate. |
| Media3 duration accuracy | NOT TESTED | Commons reports 167.4086 s; earlier Android `MediaPlayer` harness reported 137.181 s. Compare the actual Media3 value before claiming accuracy. |
| Error display | PASS | Post-retry TV screen shows `Commons HTTP 429: request limited; wait before retrying`. |
| Pairing and generated phone tone regression | NOT TESTED | Existing code retained and both APK builds pass; new runtime regression was not yet run. |
| Physical Android TV | BLOCKED | No physical stick available in this session. Model, firmware, HDMI audio, D-pad, decoder, and network path remain untested. |

Screenshots: TV home and pairing QR (historical screenshot excluded from public repository), initial generic Media3 HTTP failure (historical screenshot excluded from public repository), post-retry HTTP 429 message (historical screenshot excluded from public repository).

## Build and installation

Application source files changed: `tv_app/app/src/main/java/com/koke/tv/MainActivity.kt`; new `CommonsKaraokeSource.kt` and `CommonsRangeDataSource.kt` in the same directory. `PairingServer.kt`, the Flutter app, Gradle dependencies, and the existing protocol were not changed.

From `tv_app/`, run `.\gradlew.bat assembleDebug --console=plain`. Install `app/build/outputs/apk/debug/app-debug.apk` with `adb -s <TV_SERIAL> install -r ...`, then launch `adb -s <TV_SERIAL> shell am start -n com.koke.tv/.MainActivity`. The TV application uses its existing Media3 dependency; the Commons proof adds no new dependency. From `mobile_app/`, run `flutter analyze`, `flutter test`, and `flutter build apk --debug` to confirm the unchanged phone application still builds.

## Manual verification

1. Use the Android TV emulator or a physical TV with audible speaker/HDMI output and working internet. Record device model, Android build, network, and app APK build.
2. Open K-OKE TV. Confirm the pairing QR and phone-test-tone tile still appear. Choose **Commons proof** with D-pad/OK or emulator input.
3. Check that the screen shows the creators, Commons source, CC BY-SA 3.0, license URL, and either a Media3 duration or a specific error. If it reports HTTP 429, honor the provider's retry delay; record BLOCKED for playback controls.
4. Once Media3 reaches READY, press **Play / Pause** and listen to the output. Record whether music is actually audible and whether a lead vocal is absent or only backing vocals remain. Pause and verify sound stops; resume and verify sound returns. Player state alone does not prove audio.
5. Press **Seek +5s** after playback starts. Verify the displayed position advances and playback resumes at a later audible point. Check a ranged HTTP response and record the actual Media3 duration against Commons' 167.4086 s value. Note any discrepancy.
6. Pair the phone using the existing QR flow, start the original generated tone, then return to Commons and back to **Phone test tone**. Confirm play/pause/seek and reconnect still work. Repeat on the exact Xiaomi TV stick before asserting physical compatibility.

## Limits and next gate

The source may rate-limit clients or change availability. A cached 4 KiB `206` does not prove that the full 8.57 MB source is practically streamable from this environment. The proof's hard-coded SHA-1/license protects this one reviewed file but is not a general provider implementation. Wikimedia's [User-Agent policy](https://foundation.wikimedia.org/wiki/Policy:Wikimedia_Foundation_User-Agent_Policy/en) calls for informative client identity and operator contact for ongoing automated use; a production provider needs a project contact and rate policy before wider use. Android TV audible output, duration accuracy, seek, and physical hardware must pass before calling this route proven. The next approved task should establish a provider-supported transfer path or select another individually licensed direct-file source; no full catalog work is authorized here.
