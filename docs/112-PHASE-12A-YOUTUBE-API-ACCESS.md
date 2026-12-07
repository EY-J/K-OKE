# Phase 12A — YouTube Data API production access

**Date:** 2026-12-08. **Status:** Phone and TV release identities accepted by controlled YouTube API checks; both signed builds verified; physical-device acceptance pending.

## Evidence and root cause

- The original Phase 12A local signed Phone APK was `com.koke.mobile` 1.0.0 with SHA-1 `5E:95:2D:8C:11:96:16:B1:5D:8F:41:B9:EB:F2:6A:77:C2:E1:07:18`. The original TV APK was `com.koke.tv` 0.5.0 with SHA-1 `7B:BC:39:E9:69:EF:FC:6E:DD:32:DC:A1:8E:98:7B:49:CA:99:70:57`. Both signatures were verified with Android SDK `apksigner` and package metadata with `aapt`.
- Both ignored local key configurations are populated with distinct keys. A byte-level, in-memory inspection found each configured key inside its corresponding local release APK. Neither key, its request URL, nor response body was printed.
- Every current Phone YouTube Data API path and the TV availability verifier already send `X-Android-Package` and `X-Android-Cert`, derived from the installed package and signing certificate. The certificate is uppercase, colon-free SHA-1. The build scripts inject separate Phone and TV keys.
- A bounded diagnostic request using the Phone release package/certificate and Phone key returned **HTTP 403**, legacy reason `forbidden`, status `PERMISSION_DENIED`, structured `ErrorInfo.reason=ACCESS_DENIED`. A low-quota `videos.list` repeat returned the same result. A bounded TV-key request using the TV release package/certificate returned **HTTP 200**. These were workstation requests carrying the release identities; they are not a substitute for on-device logs.
- The owner showed that the Phone key initially allowed SHA-1 `99:80:94:3F:6E:F7:9F:7B:26:57:D2:45:42:2B:27:DD:ED:0E:8B:39`, the **debug** signer, while the official Phone release APK uses the different SHA-1 above. This release-identity mismatch explains the Phone's production denial. After the owner added the Phone release identity in Google Cloud Console, a bounded `videos.list` request and one actual `search.list` request using the release identity both returned **HTTP 200**; the search returned one result. The owner also updated the TV key's Android-app restriction; a subsequent bounded `videos.list` request using the TV release identity returned **HTTP 200**. These checks verify API acceptance for the supplied release identities, not the exact Console configuration or physical-device behavior.

Google Cloud Console configuration is owner-managed and was not directly inspected. The owner should retain Android-app and YouTube Data API v3 restrictions on both keys; do not remove restrictions to make a request succeed.

## Changes

- Phone error classification now reads both legacy `errors[].reason` and structured `error.details[].reason`. It distinguishes invalid key, Android-app restriction, API restriction, disabled API, quota and generic access denial. Debug diagnostics include the bounded structured reason and continue redacting keys and URLs. Requests and search behavior are unchanged.
- TV availability checking still fails closed on every non-200 result. It now logs only HTTP status and an allowlisted, bounded Google reason, or a generic network/TLS failure; it never logs an API key, full URL, video ID, headers, or raw body.
- Focused Phone and TV tests cover the structured error shape and safe redaction. Existing header, missing-key, success, response and failure tests remain.

## Validation and release artifacts

- Focused Flutter YouTube API tests: **10 passed**. Focused TV `TvYouTubeAvailabilityTest`: **5 passed, 0 failures**. `flutter analyze`: **no issues found**. `git diff --check`: passed.
- Both production builds used the existing local release-signing helper and separate, ignored YouTube key files. No keystore, password, key, URL with key, or response body was printed. Neither APK was installed.
- Phone: `mobile_app/build/app/outputs/flutter-apk/app-release.apk`, 72,368,240 bytes, `com.koke.mobile` 1.0.0, release signer SHA-1 `5E:95:2D:8C:11:96:16:B1:5D:8F:41:B9:EB:F2:6A:77:C2:E1:07:18`, SHA-256 `17EFDAEA4F82B5BCBD6E85DB316321F34BC26FF517A2C6F16EDA13A1B0924450`.
- TV: `tv_app/app/build/outputs/apk/release/app-release.apk`, 7,354,235 bytes, `com.koke.tv` 0.5.0, release signer SHA-1 `7B:BC:39:E9:69:EF:FC:6E:DD:32:DC:A1:8E:98:7B:49:CA:99:70:57`, SHA-256 `0551B4103183C778E4585E552ECCEDF30A5F1284B363B151C18403C3DC7583E4`.
- Android SDK `apksigner verify` exited 0 for each APK; `aapt` confirmed both package IDs and versions. These are local outputs; the existing GitHub pre-release was not changed.

## Console configuration and remaining device checks

1. The owner added `com.koke.mobile` with release SHA-1 `5E:95:2D:8C:11:96:16:B1:5D:8F:41:B9:EB:F2:6A:77:C2:E1:07:18` to the **Phone key**. The existing debug entry may remain for debug builds. The owner should confirm the key remains restricted to YouTube Data API v3, enabled in the same project.
2. The owner updated the **separate TV key** to allow Android app `com.koke.tv` with release SHA-1 `7B:BC:39:E9:69:EF:FC:6E:DD:32:DC:A1:8E:98:7B:49:CA:99:70:57`. The owner should confirm the old `None` restriction is gone and YouTube Data API v3 remains the selected, enabled API.
3. Verify the actual Phone and TV installations are the expected release-signed APKs. On a physical Phone, perform one real karaoke search and inspect the safe HTTP/reason diagnostic if it fails. On the TV, request an eligible video and inspect `KokeTvYouTubeApi` for a safe failure status/reason. Confirm TV video frames and audible audio separately.

No device was attached to ADB during this investigation, so installed physical-device package/certificate, on-device HTTP response, TV playback, and audible sound remain unverified. The new signed release builds were verified locally but not installed. Device acceptance must check Phone search, TV eligibility, actual video frames and audio on the intended hardware; a controlled workstation HTTP 200 cannot prove those outcomes.

## Subsequent Phase 12B versioned candidate

The Phase 12A APK hashes above identify the original local diagnostics builds. For a new GitHub device-acceptance pre-release, Phone was bumped to **1.0.1 code 2** and TV to **0.5.1 code 2**, then both were rebuilt with the same package IDs and production signing certificates. The final Phone APK is 72,368,244 bytes, SHA-256 `cc60c37e90572e846343f87346d594bbce50acd26e9b0d9b2b01e936c9921a74`; the final TV APK is 7,354,238 bytes, SHA-256 `040207d57f0ff5fd17ec1dc10422c878d6cdfb2568eea0b24c87991322f44135`. [Pre-release `koke-2026.12.08-rc1`](https://github.com/EY-J/K-OKE/releases/tag/koke-2026.12.08-rc1) is published with both APKs and `SHA256SUMS.txt`; GitHub's reported asset sizes and digests match the local files. Physical-device acceptance remains pending.
