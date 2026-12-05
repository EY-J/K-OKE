# Phase 8H — TV reviewer authority and independent YouTube verification

**Later update:** [Phase 8H.1](54-TV-OWNER-ENROLLMENT-AND-API-KEY-SETUP.md) added TV-local owner PIN enrollment and review actions. The blocker below describes the Phase 8H result at that time.

**Status (2026-11-21): partial, fail closed.** The TV now has an independent YouTube Data API availability checker and refreshes stale eligibility. Trusted reviewer enrollment is **blocked**; production approval/revocation and V2 shared queue/playback writes remain disabled. No phone approvals were imported.

## Authority and security

The TV registry remains the only V2 eligibility source. Its encrypted, atomic record and append-only approval/revocation history are unchanged. `PairingServer` now supplies a TV-owned availability verifier. It deliberately supplies no reviewer authority, so the default reviewer gate rejects every approval and revocation. Ordinary V2 participants have no review command or enrollment route and cannot promote themselves by sending a reviewer ID or approval flag. This also prevents repeated network guesses against a reviewer credential because there is no production review endpoint.

The TV emulator (`emulator-5556`) advertised no `secure_lock_screen`, fingerprint, or biometric feature when checked through `pm list features`. The existing TV application has no authenticated local owner or reviewer enrollment ceremony. A TV remote or an ordinary V2 participant credential cannot establish who may authorize content. A safe reviewer login, local enrollment UI, recovery and rate limiting therefore remain to be designed and tested on the target hardware. Approval writes stay closed rather than treating physical proximity or a phone claim as authorization. The existing registry API and tests exercise authorized review with an injected test authority only; that is not a production enrollment mechanism.

## TV-side availability verification

For an 11-character video ID, the TV calls the official `videos.list` endpoint with `part=status,contentDetails`. It requires one matching item, `privacyStatus=public`, `uploadStatus=processed`, and `embeddable=true`. Any `regionRestriction` is denied for now: Android locale does not prove the TV's actual network location. Missing or malformed fields, an absent key, non-200 HTTP response, redirect, oversized response, timeout or parsing error also returns no eligibility. A successful response is a screening check, **not human karaoke approval**. An actual IFrame playback may still fail due to YouTube player or rights restrictions even after metadata passes.

The TV sends `X-Android-Package` from its actual package and `X-Android-Cert` from its installed APK signing certificate SHA-1. Requests use HTTPS with 4-second connect/read timeouts; the API key and request URL are never logged. The checker is independent of phone search and phone SQLite approvals. The TV stores a positive check timestamp in the existing encrypted registry. Approval always requires a fresh TV check. Playback eligibility reuses a positive check for at most **30 minutes**; after that, the TV rechecks and persists the new timestamp before accepting the video. Failure on a required refresh denies eligibility. A missing key denies eligibility even when a previously cached check is still fresh. Revocation immediately denies future queue/playback decisions.

Google documents [`videos.list`](https://developers.google.com/youtube/v3/docs/videos/list), the [video status and regional fields](https://developers.google.com/youtube/v3/docs/videos), and [Android application restrictions for API keys](https://cloud.google.com/docs/authentication/api-keys). `processingDetails` is owner-only, so the checker uses the public `status.uploadStatus` field instead. Metadata cannot establish genuine karaoke content.

## TV API key configuration

The key is read at **TV build time** from `YOUTUBE_TV_API_KEY` and placed in the generated, ignored `BuildConfig`; no key is in repository source. This TV key must have an Android application restriction for package `com.koke.tv` and the signing SHA-1 of the APK being built, plus an API restriction to **YouTube Data API v3**. The mobile key's Android package restriction does not authorize the TV package. API keys embedded in APKs can be extracted, so Google Cloud restrictions and quota monitoring remain necessary.

For a local PowerShell build, put the TV-restricted key in an untracked `tv_app/.env.youtube-tv.txt` file (covered by `.gitignore`), then run from the repository root:

```powershell
$env:YOUTUBE_TV_API_KEY = (Get-Content 'tv_app/.env.youtube-tv.txt' -Raw).Trim()
Push-Location tv_app
try { .\gradlew.bat :app:assembleDebug } finally { Pop-Location; Remove-Item Env:YOUTUBE_TV_API_KEY -ErrorAction SilentlyContinue }
```

Do not paste the key into a terminal command or report. Use `cd tv_app; .\gradlew.bat :app:signingReport` to read the TV debug signing SHA-1. A release build requires its own signing certificate restriction. At this run, **no TV key was configured**, so no live `videos.list` request or real-video eligibility approval was performed. The keyless TV debug build intentionally denies V2 eligibility.

## Validation

Focused JVM tests cover authorized test review, unauthorized review, persistence and revocation, fabricated participant approval metadata, public/processed/embeddable parsing, private/missing/non-embeddable rejection, region checks, stale positive refresh, failed refresh and a missing-key cached approval. **11 focused JVM tests passed** (8 registry, 3 parser; zero failures or errors), and `:app:assembleDebug` passed. No mobile source changed, mobile build, APK install, emulator playback session or physical-TV check was performed for this phase. HTTP failure handling is implemented but not exercised against the live Google API because a TV-restricted key is unavailable. The parser tests use synthetic response bodies.

## Files changed

- `tv_app/app/src/main/java/com/koke/tv/TvYouTubeAvailability.kt` — independent checker and strict response parser.
- `tv_app/app/src/main/java/com/koke/tv/TvKaraokeRegistry.kt` — 30-minute persisted refresh and missing-key fail-closed gate.
- `tv_app/app/src/main/java/com/koke/tv/PairingServer.kt` — checker injection; reviewer gate remains closed.
- `tv_app/app/build.gradle.kts` — optional, validated TV build key in generated `BuildConfig`.
- `tv_app/app/src/test/java/com/koke/tv/TvYouTubeAvailabilityTest.kt` and `TvKaraokeRegistryTest.kt` — focused security and refresh tests.
- This report, `PROJECT_STATUS.md`, and `CHANGELOG.md`.

## Phase 8I entry condition

Choose and verify a trustworthy TV-local owner enrollment method on the actual TV hardware; implement reviewer authentication, protected local review actions, attempt limits and recovery; configure a TV-restricted API key; then test live availability and human-reviewed approval/revocation before enabling any production V2 writes. Keep V1 and the current search-only UI during that work. The synchronous verifier can block a caller for up to its network timeouts; move review and stale checks off the UI thread before enabling production operations.
