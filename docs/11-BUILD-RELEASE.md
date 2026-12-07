# Build and verify Android APKs

## Phase 12B versioned device-acceptance candidate (2026-12-08)

Phone **1.0.1, version code 2** (`com.koke.mobile`) and TV **0.5.1, version code 2** (`com.koke.tv`) were rebuilt with the existing protected release-signing helper and their separate ignored YouTube configurations. Both update the previously published code-1 builds without changing their package IDs or production signing certificates. Android SDK `aapt` confirmed metadata; `apksigner verify` succeeded; each APK's signer SHA-1 matched its external JKS certificate.

| Asset | Bytes | SHA-256 |
| --- | ---: | --- |
| `K-OKE-PHONE-1.0.1.apk` | 72,368,244 | `cc60c37e90572e846343f87346d594bbce50acd26e9b0d9b2b01e936c9921a74` |
| `K-OKE-TV-0.5.1.apk` | 7,354,238 | `040207d57f0ff5fd17ec1dc10422c878d6cdfb2568eea0b24c87991322f44135` |

The Git-ignored `release-candidate/phase-12b/` directory contains the exact named APK copies and `SHA256SUMS.txt` for [the device-acceptance pre-release `koke-2026.12.08-rc1`](https://github.com/EY-J/K-OKE/releases/tag/koke-2026.12.08-rc1). Controlled Phone `search.list` and Phone/TV `videos.list` calls with their release identities returned HTTP 200 after owner-managed Google Cloud corrections. Physical TV video, sound, and update installation still need device acceptance. No APK was installed during this release preparation.

## Historical local candidate (2026-12-05; later published as a pre-release)

The Phase 11F.1 Phone 1.0.0 APK and Phase 11E TV 0.5.0 APK passed package and APK-signature checks. Their public signer certificate SHA-256 fingerprints matched the existing external JKS certificates. Phone SHA-256: `29d3c68a08d22c30ce9651d492afe967c7c924f478af17224d0ab62d237668bd`; TV SHA-256: `80dfa22b04ef834877bdc90abae5036e6ea980b8969b1d2d9a2a88239f4dbf8d`. The Phone APK embeds the owner-provided Platinum catalog, whose distribution as part of K-OKE is explicitly authorized. Neither APK was installed for this audit. The local, Git-ignored `release-candidate/` directory contains named copies and release files.

## Checked Phase 11D release record

These artifacts were found locally and checked with Android SDK `aapt` and `apksigner`. They are ignored by Git; a new clone must build or obtain them separately. The signing certificate match to each production keystore was reported by the project owner and was not independently repeated in this documentation pass.

| App | Package / version | SDK min / target / compile | APK size | Verified signing schemes |
| --- | --- | --- | ---: | --- |
| Phone | `com.koke.mobile`, `1.0.0` (code 1) | 24 / 36 / 37 | 72,351,860 bytes | v2 yes; v1 no |
| TV | `com.koke.tv`, `0.5.0` (code 1) | 23 / 36 / 37 | 7,354,238 bytes | v1 and v2 yes |

Phone path: `mobile_app/build/app/outputs/flutter-apk/app-release.apk`. TV path: `tv_app/app/build/outputs/apk/release/app-release.apk`. Both APKs passed Android SDK signature verification in this documentation pass; no new APK was built or installed. Version codes have **not** been advanced for a later update. Check the highest code distributed before the next release.

## Debug builds

From the repository root, the key-safe scripts read ignored local YouTube configuration and do not print the keys in normal output:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-mobile-with-youtube.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-tv-with-youtube.ps1
```

Debug APKs use debug signing and must not be published as production artifacts.

## Production signing and local builds

The existing phone and TV JKS files are separate and stay in `D:\KOKE_SIGNING`, outside this Git repository. The release Gradle guards require the correct store file, alias, store password and private-key password, and never fall back to debug signing. The helper uses masked prompts and stores passwords as Windows DPAPI-encrypted local files. These encrypted files are tied to the Windows user profile and machine; keep a separate secure backup of the keystores and passwords. Do not commit any of them.

If local signing has **not** been initialized, the owner runs the following two commands and enters passwords at the masked prompts. Initialization refuses to overwrite existing password files:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\release-signing-local.ps1 -App Mobile -Action Initialize
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\release-signing-local.ps1 -App TV -Action Initialize
```

Validate both signers without building, then call the existing key-safe build paths through the helper:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\release-signing-local.ps1 -App Mobile -Action Validate
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\release-signing-local.ps1 -App TV -Action Validate
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\release-signing-local.ps1 -App Mobile -Action Build
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\release-signing-local.ps1 -App TV -Action Build
```

For CI, the existing `KOKE_MOBILE_RELEASE_*` and `KOKE_TV_RELEASE_*` environment variables can come from a protected secret store. Keep the two ignored YouTube API configurations separate from signing credentials. No production keystore is generated by these scripts.

## Verify every new artifact

Use Android SDK build tools from your local SDK installation, replacing placeholders with actual paths:

```powershell
& <ANDROID_SDK_BUILD_TOOLS>\apksigner.bat verify --verbose --print-certs <APK_PATH>
& <ANDROID_SDK_BUILD_TOOLS>\aapt.exe dump badging <APK_PATH>
```

Check package, version code/name, min/target SDK, ABI, size and signing certificate against the intended release record. Compare the certificate fingerprint with the production keystore and Google Cloud Android API-key restrictions. For direct APK installs, restrict the key to the APK's signing certificate and package; for Play distribution, the delivered app-signing certificate may differ from an upload certificate. Restrict each key to YouTube Data API v3. External Google Cloud restrictions and physical-device acceptance remain pending. A signed APK is **not** by itself a public-release approval.

Release shrinking/obfuscation was left unchanged because the WebView/IFrame, WSS and Flutter plugin paths have not been validated under a different release shrinker configuration. See [compatibility](03-COMPATIBILITY.md) and [current status](../PROJECT_STATUS.md).

## Production YouTube Data API access (Phase 12A)

Use **two separate keys** in Google Cloud Console. For each key, enable **YouTube Data API v3** in that key's project, set **API restrictions → Restrict key → YouTube Data API v3**, and set **Application restrictions → Android apps**. Add the installed APK's package and signing-certificate SHA-1:

| Key | Package | Release APK SHA-1 |
| --- | --- | --- |
| Phone | `com.koke.mobile` | `5E:95:2D:8C:11:96:16:B1:5D:8F:41:B9:EB:F2:6A:77:C2:E1:07:18` |
| TV | `com.koke.tv` | `7B:BC:39:E9:69:EF:FC:6E:DD:32:DC:A1:8E:98:7B:49:CA:99:70:57` |

These fingerprints were rechecked against the local signed release APKs on 2026-12-08. The Phone debug certificate `99:80:94:3F:6E:F7:9F:7B:26:57:D2:45:42:2B:27:DD:ED:0E:8B:39` is different and does **not** authorize the release APK. Keep its entry only if debug builds need the same key; add the release entry separately. The TV key's earlier `None` application restriction must be replaced with its TV release identity; unrestricted access is not a production fix.

The Phone and TV code already send `X-Android-Package` and an uppercase, colon-free `X-Android-Cert` computed from the installed signing certificate on every YouTube Data API request path. The existing ignored build configurations supply their respective keys. Never paste a key or full keyed request URL into logs or reports. See [Google's Android key restriction instructions](https://docs.cloud.google.com/docs/authentication/api-keys#android_apps) and [YouTube Data API errors](https://developers.google.com/youtube/data/reference/rest/v3/core_errors).

After saving Console changes, verify a restricted request from the official release APK on a physical device. Existing APKs need no rebuild for a Console-only restriction correction. Rebuild only when source or injected key content actually changes, then recheck package, SHA-1, SHA-256, and on-device search/TV video eligibility. The [Phase 12A report](112-PHASE-12A-YOUTUBE-API-ACCESS.md) records the current diagnostic evidence and remaining device checks.
