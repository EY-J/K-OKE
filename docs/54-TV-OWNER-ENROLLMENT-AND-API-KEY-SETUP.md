# Phase 8H.1 — TV owner enrollment and API key setup

**Status (2026-11-21): implemented and focused JVM-tested; TV emulator owner enrollment and process-restart persistence verified. Live YouTube API and physical TV remain unverified.** Production V2 shared queue/playback writes remain closed. V1, V2 pinned WSS/QR, phone search, and existing review records were not migrated or cleared.

## Local owner enrollment

On the TV, select **TV owner review** using the D-pad. Before any owner exists, enter and confirm a private 8–12 digit PIN using the TV's on-screen number pad. Repeated-digit and simple ascending/descending PINs are rejected. The first enrollment is allowed only when neither a verifier file nor its Android Keystore key exists. A missing/corrupt file with a surviving key reports **unavailable**, not a fresh setup. No V1/V2 phone command can reach enrollment or review mutation.

The PIN is processed with PBKDF2-HMAC-SHA256 (210,000 iterations, random 32-byte salt, 256-bit verifier). The salted verifier, attempt counter and lockout state are in an `AtomicFile` encrypted/authenticated with AES-256-GCM under a non-exportable Android Keystore app key. No plaintext PIN is persisted or logged. A PIN attempt is committed **before** comparison; failed storage writes deny authentication. Five failed attempts trigger a five-minute lockout. Subsequent five-failure cycles increase the delay to 15 minutes, one hour, then 24 hours. The lockout survives app restart. A backward device-clock jump denies verification until clock consistency is restored; a privileged actor who can advance the system clock may shorten a lockout, so OS time integrity remains part of the threat model. Android Keystore hardware backing on the physical TV is not established; the design requires Android Keystore AES-GCM and PBKDF2-HMAC-SHA256 support and fails closed if unavailable. Android documents [Keystore key parameters](https://developer.android.com/reference/android/security/keystore/KeyGenParameterSpec) and [key generation](https://developer.android.com/reference/android/security/keystore/KeyGenParameterSpec.Builder).

The owner PIN is **not** a participant credential. A successful check creates only a synchronous, thread-local `tv-owner` capability for one local action. It is removed immediately afterward. The TV review screen requires the owner to watch/listen to the current video, confirm audible karaoke backing, picture and lyrics (or intentional instrumental display), then enter the PIN to approve. The existing TV registry independently checks YouTube availability before writing its approval event with reviewer ID, video ID, reason and timestamp. Revocation likewise requires the PIN and appends a revocation event. The title shown on this local screen comes from the current session metadata and must be checked by the human reviewer; it is not proof of karaoke content. An approved video remains subject to the TV registry's availability refresh and can be revoked.

The local review screen is reached from the existing TV home interface without changing the phone UI. The video must still be current; approval additionally requires the player to be in playing or paused state. This state is only a guard: **the owner's own listening and visual inspection are required**. An IFrame state does not prove audio. Local approval/revocation runs on a worker thread, so the API call does not block TV rendering. No WebSocket protocol or participant permission changed.

### Recovery

If the owner remembers the PIN, continue using it; there is no remote reset. If the PIN is lost or the encrypted verifier becomes unavailable, there is **no PIN bypass**. The owner must deliberately reset K-OKE application storage from Android TV Settings or an authorized local ADB session, then enroll again and re-review content. This also deletes local pairing, registry and queue data; export/record any needed audit evidence first. The app never clears data automatically. A physical-device recovery exercise has not been performed.

## Separate TV YouTube API key

The TV checker still uses `videos.list` independently. The TV Gradle build reads **`YOUTUBE_TV_API_KEY`**; the new `tools/build-tv-with-youtube.ps1` reads the key from Git-ignored **`tv_app/.env.youtube-tv.txt`**, validates its format, supplies the environment variable for a TV debug build, and does not print it. `.gitignore` covers the file. The mobile application's key or Android restriction cannot be reused without a separately authorized TV package entry. The generated `BuildConfig` is inside the APK, so the key is extractable from the APK even though absent from source and logs; Android application/API restrictions and quota monitoring remain necessary.

Create a **separate Google Cloud API key** with:

| Setting | Debug TV value |
| --- | --- |
| Application restriction | Android apps |
| Package name | `com.koke.tv` |
| SHA-1 signing certificate | `99:80:94:3F:6E:F7:9F:7B:26:57:D2:45:42:2B:27:DD:ED:0E:8B:39` |
| API restriction | YouTube Data API v3 only |

This SHA-1 came from `:app:signingReport` and was independently matched against the **built debug APK** with Android SDK `apksigner verify --print-certs` (digest `9980943f6ef79f7b2657d245422b27dded0e8b39`). It applies only while the current debug keystore signs the APK. **Release SHA-1: UNKNOWN — no release signing configuration exists.** Before a production release, create/select the release signing identity, get its exact SHA-1 from the final release APK or Play App Signing certificate as applicable, and register a release-specific Android restriction. Never use the debug SHA-1 for a differently signed APK.

From the repository root, save the key alone in `tv_app/.env.youtube-tv.txt` (no JSON or quotes) without pasting it into a terminal command. Then run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-tv-with-youtube.ps1
```

The key is not supplied to phones. If the file/environment key is missing or invalid, the script refuses the configured build. A direct keyless Gradle build remains possible for development but **V2 eligibility fails closed**, including cached approvals. At this phase, no TV key was present; no live API call or real approval was performed. Google documents [`videos.list`](https://developers.google.com/youtube/v3/docs/videos/list) and [API-key Android application restrictions](https://cloud.google.com/docs/authentication/api-keys).

## Validation and limits

- Focused JVM tests: **13 passed** (5 owner-PIN, 8 TV registry; zero failures/errors). They cover first enrollment, no re-enrollment, participant identity denial, one-call local authorization, failed PIN lockout across restart, corrupt/lost verifier fail-closed, persistence failure before PIN comparison, approval/revocation and audit reload. Existing keyless registry test remains green.
- TV `:app:assembleDebug`: **passed**. `:app:signingReport` and `apksigner` agreed on the debug SHA-1. The key-safe script was exercised with no local key file and correctly refused to build without printing a key. Source inspection found no PIN/API-key logging in the new paths.
- The final TV APK was installed once on `emulator-5556` with `adb install -r`, without clearing data. The emulator identified itself as a Leanback TV; D-pad/Tab navigation reached **TV owner review**, and its on-screen setup panel and PIN keypad opened. The owner personally entered a private PIN and confirmed **“TV owner enrolled”** without disclosing the PIN. The private verifier file was present by filename only; its content was not read. After a TV-app force-stop/relaunch, the owner panel showed approval/revocation controls instead of the initial enrollment prompt. No K-OKE AndroidRuntime crash was observed in the available Logcat.
- **Not tested:** physical Mi TV Stick Keystore behavior; live key-restricted `videos.list`; owner-approved real video; live lockout/recovery; release signing; audible playback. No app data was cleared.
- A rooted or compromised TV can defeat app-local authorization; the PIN is not a substitute for OS integrity. Initial enrollment assumes physical control of the TV before it is shared. No mechanism proves a person is the owner beyond that local setup ceremony.

## Exact changed files

- `tv_app/app/src/main/java/com/koke/tv/TvOwnerPin.kt` — PIN persistence, hashing, lockout and local reviewer capability.
- `tv_app/app/src/main/java/com/koke/tv/PairingServer.kt` — local-only owner and review calls; registry reviewer injection.
- `tv_app/app/src/main/java/com/koke/tv/MainActivity.kt` — small D-pad owner panel and background local review actions.
- `tv_app/app/src/test/java/com/koke/tv/TvOwnerPinTest.kt` — focused owner and registry integration tests.
- `tools/build-tv-with-youtube.ps1` — key-safe configured TV debug build.
- `docs/adr/ADR-021-tv-local-owner-pin-review.md`, `docs/adr/README.md`, and `docs/adr/ADR-020-tv-owned-karaoke-review-registry.md` — decision and cross-reference.
- This report, a forward link in `docs/53-TRUSTED-REVIEWER-AND-YOUTUBE-VERIFICATION.md`, `README.md`, `PROJECT_STATUS.md`, and `CHANGELOG.md`.

## Next verification

The owner has enrolled on the TV emulator. Next, configure a TV-restricted key and inspect one actual video before approval; the local lockout/recovery flow and physical Mi TV Stick still need verification. Use the TV's final signing certificate for physical/release builds. Production V2 shared writes remain off until the separate cutover decision and full security review.
