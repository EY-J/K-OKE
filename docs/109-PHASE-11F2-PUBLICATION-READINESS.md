# Phase 11F.2 — GitHub publication readiness (2026-12-05)

> Historical audit. Phase 11F.3 owner authorization superseded the catalog and K-OKE branding rights blockers below. The file records why Phase 11F.2 did not publish; use the latest `PROJECT_STATUS.md` for current publication state.

## Result

**Public publication is on hold.** No file was staged, committed, pushed, tagged, released, or installed. The existing `EY-J/K-OKE` repository is public and empty. The local branch is `main`; the specified URL was added as `origin`. A global Git author identity exists. GitHub CLI is unavailable, and the connected GitHub app has read access only. Those tooling limits did not cause the hold: the asset-rights and source-completeness checks below did.

## Blocking findings

1. The required `mobile_app/assets/songbook/platinum-p59-v2.json` is derived from the supplied commercial Platinum Volume 59 PDF. Redistribution rights are not documented. The file is now Git-ignored. A fresh public clone would therefore lack a required Flutter asset and cannot build the complete Phone app without a separately supplied private catalog.
2. The verified Phone release APK contains `assets/flutter_assets/assets/songbook/platinum-p59-v2.json`. Uploading the APK would distribute the catalog. The instruction not to publish PDF-derived catalogs applies to release assets as well as source files. The locally prepared APK is **not approved for upload**.
3. The supplied logo and its generated launcher/banner derivatives also need an explicit public-redistribution decision. Source and both APKs contain branding assets. No license file was invented or added.
4. A complete reviewed initial-commit allowlist is not yet available. The historical Markdown archive contains 131 links to screenshots that `.gitignore` excludes. Publishing all historical reports unchanged would create broken links. The two previously approved Phone screenshots were visually rechecked and contain no QR, PIN, or visible credential. The other 228 historical screenshots remain excluded.
5. Physical device acceptance and the external Google Cloud release-certificate API restrictions remain unverified. Neither condition is implied by an APK-signature check.

## Local preparation completed

- Added the exact `https://github.com/EY-J/K-OKE.git` origin without changing remote visibility. The GitHub API reported zero branches, no commits (empty repository), and no releases. The suggested `koke-2026.12.05-rc1` tag was not created.
- Updated current Phone/TV installation and connection documentation for Phase 11E automatic TV opening and Phase 11F.1 manual-unpair rules. Added Xiaomi Mi TV Stick transfer instructions. Corrected one missing README prototype-directory link. Current README and affected guide relative links resolve locally.
- Extended `.gitignore` for PDF files, both Platinum JSON catalogs and local release candidates. Existing rules exclude APK/AAB outputs, local YouTube configuration, JKS/DPAPI credentials, Gradle/Flutter caches, `local.properties`, and 228 historical screenshots. `git check-ignore` confirmed representative sensitive paths. A bounded token/private-key pattern scan of nonignored source text found no obvious key material; this is not a complete review of every publication candidate.
- Created the Git-ignored `release-candidate/` directory with separate named APK copies, `RELEASE-NOTES.md`, `APK-METADATA.md`, `INSTALLATION.md`, and `SHA256SUMS.txt`. These are local drafts, not a GitHub pre-release.

## APK verification

| Asset | Package and version | Bytes | Min / target SDK | Signature | SHA-256 file hash |
| --- | --- | ---: | --- | --- | --- |
| `K-OKE-PHONE-1.0.0.apk` | `com.koke.mobile` 1.0.0, code 1 | 72,351,860 | 24 / 36 | APK v2 | `29d3c68a08d22c30ce9651d492afe967c7c924f478af17224d0ab62d237668bd` |
| `K-OKE-TV-0.5.0.apk` | `com.koke.tv` 0.5.0, code 1 | 7,354,236 | 23 / 36 | APK v1 and v2 | `80dfa22b04ef834877bdc90abae5036e6ea980b8969b1d2d9a2a88239f4dbf8d` |

Android SDK `aapt` verified package/version metadata and `apksigner verify --verbose --print-certs` verified signature schemes. The public SHA-256 signer fingerprints matched the respective existing external JKS certificates. The TV source files checked were older than its 2026-12-04 Phase 11E release APK; Phone source files checked were older than its 2026-12-05 Phase 11F.1 release APK. Named local copies match the original APK hashes. No keystore or password was copied into the repository.

## Required before GitHub publication

1. Confirm catalog and brand redistribution rights **or** approve a product/source packaging change that excludes them from public artifacts while keeping the Phone build usable. Do not upload the current Phone APK under the present instruction.
2. Review a concrete initial-commit allowlist file by file. Include only the two approved screenshots. Exclude or repair historical documents with links to excluded captures. Check all relative links against the actual staged tree, not merely local files.
3. Run `git diff --cached --check`, inspect `git diff --cached --name-only` and the complete staged diff, and scan staged content for secrets and personal data before the initial commit. Never use `git add .` or force-push.
4. Verify the release Google Cloud package/certificate restrictions and perform physical phone/TV acceptance: direct LAN pairing, two-phone join/reconnect, manual TV switch, song eligibility, queue/Remote control, TV video and audible karaoke, and safe update behavior.
5. Only after the publication and acceptance gates pass, create the initial commit and push `main` normally. Prepare a clearly marked GitHub pre-release with the two APKs, notes, checksums and installation guide; verify the remote tag is still unused. GitHub CLI authentication or another approved release-upload method will be needed.

The local draft installation instructions are in `release-candidate/INSTALLATION.md`; the current user-facing guides are [Phone installation](04-PHONE-INSTALLATION.md), [TV installation](05-TV-INSTALLATION.md), and [Connection](06-CONNECTION-GUIDE.md).

If the gates are later resolved and `gh` remains unavailable, the manual release path is: push the reviewed initial `main` commit; open `https://github.com/EY-J/K-OKE/releases/new`; select or create unused tag `koke-2026.12.05-rc1` from `main`; enter the draft release title and notes; attach the two named APKs plus `SHA256SUMS.txt`, `APK-METADATA.md`, and `INSTALLATION.md` from the local ignored `release-candidate/` directory; select **Set as a pre-release**; review the asset names and checksums; then publish. Do not perform those steps while the catalog-rights blocker remains.
