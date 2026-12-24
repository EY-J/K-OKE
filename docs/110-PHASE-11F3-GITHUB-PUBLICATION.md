# Phase 11F.3 — GitHub source publication and device-acceptance pre-release

> Historical publication record. Phase 11G removed the two Phone screenshots and the local screenshot inventory from the current source tree. The pre-release APK assets and this report's original publication facts remain unchanged. See [the cleanup report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/111-PHASE-11G-REPOSITORY-CLEANUP.md).

**Date:** 2026-12-05<br>
**Status:** Source and pre-release published; physical-device acceptance pending.

## Owner authorization and source

The owner supplied the Platinum Volume 59 catalog source and explicitly authorized distribution of the active catalog metadata as part of K-OKE. The owner separately confirmed rights to distribute the official K-OKE logo and its Phone/TV derivatives. Neither authorization was generalized to music, videos, lyrics, unrelated imagery, or a source-code license. No `LICENSE` file was created.

The initial reviewed source commit is [`aa8fc15c12f78e57f7d87acd99b2c7433a2053e0`](https://github.com/EY-J/K-OKE/commit/aa8fc15c12f78e57f7d87acd99b2c7433a2053e0) on `main`. It contains 365 selected files: Android Phone and TV source/tests/resources, build and catalog tools, shared historical documentation, and project documents. `platinum-p59-v2.json` is the only included Songbook catalog. It is the Flutter asset declared in `mobile_app/pubspec.yaml`; its exact bytes and SHA-256 match the asset embedded in the existing Phone release APK. A fresh source clone therefore contains the complete catalog required by the Phone build.

At initial publication, two reviewed Phone images were included; Phase 11G later removed them from the current source tree. The other historical captures, source PDF, old v1 catalog, local API/signing credentials, private keys, build outputs, and release APKs were excluded from Git. The unsupported local iOS scaffold remained untracked and was not deleted. The original staged tree had zero missing relative links.

Before committing, `git diff --cached --check` passed. The staged file list had no disallowed APK, PDF, keystore, credential, or extra screenshot paths. A high-confidence token/private-key literal scan found no matches. The public remote was empty before the normal `main` push; no force push or visibility change occurred. The previously unused annotated tag `koke-2026.12.05-rc1` points to the initial source commit.

## Verified release artifacts

The existing signed production APKs were reused without rebuilding or installation. Android SDK `aapt` confirmed package/version/SDK metadata, and `apksigner` verified signatures. Their public signer certificate fingerprints had already matched the respective external JKS certificates; no keystore or password was copied into Git or the release.

| Asset | Package / version | Min / target SDK | SHA-256 |
| --- | --- | --- | --- |
| [K-OKE-PHONE-1.0.0.apk](https://github.com/EY-J/K-OKE/releases/download/koke-2026.12.05-rc1/K-OKE-PHONE-1.0.0.apk) | `com.koke.mobile` 1.0.0, code 1 | 24 / 36 | `29d3c68a08d22c30ce9651d492afe967c7c924f478af17224d0ab62d237668bd` |
| [K-OKE-TV-0.5.0.apk](https://github.com/EY-J/K-OKE/releases/download/koke-2026.12.05-rc1/K-OKE-TV-0.5.0.apk) | `com.koke.tv` 0.5.0, code 1 | 23 / 36 | `80dfa22b04ef834877bdc90abae5036e6ea980b8969b1d2d9a2a88239f4dbf8d` |

Phone certificate SHA-256: `54c4c16a15e022f0ad6ab16b212163bad578a0a18afac80b64e8a2b23bcb0922`. TV certificate SHA-256: `9ba760f40f9e4000837e030e5094a160c7d01bf2550d478cd1fa93b65890fcf1`.

The [GitHub device-acceptance pre-release](https://github.com/EY-J/K-OKE/releases/tag/koke-2026.12.05-rc1) is published with both APKs, [SHA256SUMS.txt](https://github.com/EY-J/K-OKE/releases/download/koke-2026.12.05-rc1/SHA256SUMS.txt), release notes, installation instructions, and APK metadata. GitHub's public release API reported `draft=false`, `prerelease=true`, and six uploaded assets. Each asset's GitHub size and SHA-256 digest matched the local prepared file. The release tag and remote `main` were read back after publication.

## Remaining device acceptance

No physical-device test was performed during publication. Before promoting this candidate, verify direct same-LAN QR/PIN pairing on the actual TV and at least two phones; secure reconnect, manual Unpair when changing TVs/sessions, independent TV video eligibility, shared queue and Remote controls, video picture and audible karaoke, automatic next-song playback, and data-preserving update behavior. Confirm Google Cloud API restrictions accept the release signing certificates on those installed devices. Emulator success and APK signature checks do not establish these outcomes.
