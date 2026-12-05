# Final GitHub pre-publication audit

**Date:** 2026-12-03. **Scope:** read-only source/Git inspection and documentation/ignore-rule corrections. No application source, APK, emulator data, Git index, commit, or remote was changed.

## A. TV activation investigation

The current TV UI does expose a conditional local owner action. `MainActivity.kt` `availableOwnerAction` selects **Set up owner PIN** if unenrolled, **Open shared session** if enrolled but closed, and **Activate playback** if open and authority is not active. `JoinSharedSessionContent` renders that action as a focusable TV button, and `OwnerPinPrompt` asks for the existing 8–12 digit PIN. `TvHome` dispatches the entered PIN to `PairingServer` for each operation.

`PairingServer.openSharedSessionOnTv` authenticates the owner PIN and calls `V2JoinAuthority.openSession`, which creates a new session ID and six-digit shared pairing PIN. `PairingServer.v2Invitation` returns a QR payload only when the secure listener is ready and the session is open. Thus a fresh TV does **not** automatically display a usable invitation or start a session without a local person enrolling/opening it.

`PairingServer.activateV2OnTv` separately authenticates the owner PIN and calls `TvSessionAuthority.activateV2`. Its one-way persisted authority latch requires an owner-authorized action, ready pinned-WSS listener, configured TV YouTube API key, disconnected V1 controller and `eligibility.hasCurrentApprovedVideo()`. The latter checks for a non-revoked **approved** registry record and revalidates its availability. `TvKaraokeRegistry.approve` has no current production caller; the TV Owner Review UI was retired. Therefore a new TV install with an empty registry cannot activate production shared writes through the current UI. The button can appear but its action will fail. This is a source-backed application issue, not a QR pairing failure or ordinary session initialization.

The local PIN is a credential, not a person/account ID: whoever has physical TV access and the enrolled owner PIN can perform the action. No phone command can activate authority. Once the persistent latch is active, reopening a later session still requires the owner PIN, but the latch need not be activated again. If the session is already open but inactive, guests may join while Add/Remote remain unavailable. `V2SessionHub.queueCommand` and `playbackCommand` reject writes until authority is active; after activation, the TV screens search-result metadata and an authenticated phone with a nickname may request the first eligible song without per-song review. These are distinct gates.

**Product decision mismatch:** The stated desired flow has automatic TV QR/PIN creation and no Owner Activation. Current source requires enrollment/opening and an additional PIN-protected one-way activation. Documentation now states the implemented behavior and the fresh-install blocker, rather than presenting the desired flow as implemented. The application policy and security design need a separate, explicit decision and code fix; this audit does not weaken the existing gate.

## B. Confirmed karaoke access sequence

1. TV owner enrolls an 8–12 digit local PIN on first use, then opens the shared session with it.
2. TV generates the session QR and separate six-digit shared PIN once the secure listener is ready. Guests can join using the current invitation and individual credentials.
3. If the authority latch is inactive, a TV-local owner action is required. On a fresh install, the approved-record prerequisite currently prevents that action from succeeding.
4. In an already activated session, authenticated guests with configured nicknames may add metadata-screened karaoke results. TV queue/playback revisions and authority stay in force. An accepted queue request is not proof that YouTube playback succeeded.

## C. Screenshot approval inventory

The [file-by-file inventory](screenshots/PUBLICATION-INVENTORY.csv) covers all **230** PNGs in `docs/screenshots/`. All were reviewed in twelve 20-image contact sheets; the two approved Phone images were also checked at full size. This is a conservative visual publication review, not OCR or credential decoding. Seven additional `docs/phase4-*.png` images were inspected individually and excluded as obsolete V1/development screenshots.

| Decision | Count | Examples / reason |
| --- | ---: | --- |
| Approved for GitHub | 2 | `mobile-responsive-home-412x914.png` and `global-ui-light-songbook.png`: current Phone Home/Songbook composition; no visible QR, PIN or personal detail. |
| Needs recapture | 25 | Branding, global/theme, Connection, Remote, alphabet and direct-search captures that may predate later UI revisions. Capture current screens, then review again. |
| Excluded | 203 | Historical V1/phase evidence, old TV/video frames, diagnostics, visible invitation QR, and duplicate files. |

Visible historical QR invitations include `phase-0.5c-tv-disconnected.png`, `phase-0.5c-tv-pairing.png`, `phase-1b-home.png`, `phase-1b-http-429.png`, `phase-1-commons-home.png`, `phase-1-commons-http-429.png` and `phase-1-commons-initial-http-429.png`. These must not be published, even if expired. Other connection/debug captures are excluded because small on-screen identifiers or diagnostics may be present. Several old TV captures contain third-party YouTube video imagery or lyrics; their redistribution rights have not been established. No current TV screenshot is approved.

Seven SHA-256 exact-duplicate pairs were found: `phase-0.5b-tv-back/tab`, `phase-0.5b-tv-keyboard/select`, `phase-0.5c-tv-before-drop/image-paired`, `phase6-tv-idle`/`phase71-song3-late`, `phase71-next-to-idle-tv2`/`phase71-replay-for-stop`, `phase71-phone-pause-2`/`phase71-seek-backward`, and `phase71-totoy-after-tv-restart`/`phase71-totoy-both-restarted-tv`. These are redundant historical evidence, not public product captures.

`.gitignore` now excludes all `docs/screenshots/*.png` except the two approved files, plus the seven `docs/phase4-*.png`. Originals were not deleted. Historical phase reports still reference many excluded screenshots; those links would not resolve in a selective first publication. Keep the reports local or explicitly repair/redact their image references before publishing the full archive.

## D. Sensitive-file and candidate audit

Before the new screenshot ignore rules, Git reported **634** untracked non-ignored candidates. Their top-level breakdown was `docs/` 381, `mobile_app/` 157, `tv_app/` 70, `tools/` 17, `shared/` 2, `prototypes/` 1 and six root files. The 230 historical screenshot PNGs accounted for about 72.9 MB. Path/extension inventory and bounded textual token-pattern checks covered the candidate tree; no candidate filename had a prohibited keystore, `.env`, local-properties, DPAPI, APK/AAB or database form. The token-pattern scan found no obvious Google API key, private-key block, GitHub token or AWS access-key ID in readable source/docs. A pattern scan cannot prove every arbitrary secret is absent.

The root and app-specific ignore rules exclude JKS/keystores, DPAPI files, `.env` and `.env.*`, `local.properties`, signing/property files, APK/AAB outputs, Gradle/Flutter caches, local databases and media. `git check-ignore` confirmed the local Phone/TV API config, Android local properties and both release APK paths are ignored. Production signing JKS and DPAPI password files live outside this repository. No credentials or keystore contents were printed or copied. Generic external signing-path references in docs/tools are not passwords.

Additional publication decisions: `mobile_app/assets/songbook/platinum-p59-v2.json` is the **active required** catalog asset; `platinum-p59-v1.json` is a historical unused asset and should be omitted from a minimal baseline. The active 7,637-entry catalog was derived from a commercial PDF, so metadata/compilation publication rights need owner review before a **public** repository. The supplied K-OKE logo and Inter/Sora font files have separate provenance; font OFL files are present. `mobile_app/ios/` is scaffold content, not evidence of iOS V2 support. `prototypes/` and `shared/PROTOCOL-DRAFT.md` are historical and need not enter a first baseline. These are policy/relevance questions, not evidence of a leaked secret.

## E. Recommended first-publication file list

After rights and activation decisions, use explicit path selection for `.gitignore`, `AGENTS.md`, `README.md`, `CONTRIBUTING.md`, `PROJECT_STATUS.md`, `CHANGELOG.md`, the current `docs/01`–`docs/12` guides, relevant ADRs, the audit and screenshot inventory, the two approved PNGs, application source/build manifests/tests/resources, and the key-safe `tools/` scripts. Include the active `platinum-p59-v2.json` only when publication rights are cleared; the app cannot build a complete Songbook from source without it. Include font license texts with their font assets. Explicitly omit `platinum-p59-v1.json`, `prototypes/`, obsolete shared drafts and historical screenshot captures from a minimal public baseline. Review each selected historical report before including it because it may link to excluded images or describe obsolete functionality.

Do not use `git add .` for this initial tree. Before any commit, examine `git diff --cached --name-only`, `git diff --cached --check`, the staged diff and any binary files. This report is a staging recommendation, not an action taken.

## F. License and publication policy

No root `LICENSE` exists. In a **private** GitHub repository without a license, access is limited by repository permissions and default copyright continues to apply. In a **public** repository without a license, GitHub users may view/fork under GitHub's terms, but no general permission to reuse, modify or distribute is granted by the owner. MIT permits broad commercial reuse with preservation of copyright/license notices. Apache-2.0 is also permissive, with explicit patent grants and notice/change conditions. A proprietary/all-rights-reserved publication does not grant general source reuse; state the terms clearly if public visibility is chosen. A code license does not automatically license the Platinum catalog, K-OKE logo, YouTube frames or third-party fonts/media. The owner must choose the policy; none was selected or created in this audit. See [GitHub licensing guidance](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/licensing-a-repository), [MIT](https://choosealicense.com/licenses/mit/) and [Apache-2.0](https://choosealicense.com/licenses/apache-2.0/).

**Recommendation:** Keep any initial remote private until catalog/brand rights, activation behavior, image references and release restrictions are resolved. Decide whether the code itself should be open source separately from whether third-party metadata/assets may be public.

## G. Git readiness

Branch `main` is unborn: **zero commits, zero tracked files, zero staged files**, and no remote. Repository-local author name/email are unset (a global Git identity exists but was not printed). The tree is wholly untracked; local `.git` metadata was not changed. The updated ignore rules reduce the pre-existing 634 candidates by 235 image files. With the screenshot inventory and this report added, the expected non-ignored candidate count is **401**; verify the count again immediately before staging. Ignored local/build files remain on disk. No staging, commit, remote creation or push occurred.

## H. Documentation corrections

README and current overview/features/TV-installation/connection/troubleshooting/architecture guides now state the fresh-install activation blocker explicitly. ADR-025 has a current-implementation note distinguishing its historical review/preview decision from the retired UI. The screenshot README and Git guide explain the image exclusion, rights limits and selective staging. `PROJECT_STATUS.md` and `CHANGELOG.md` record this audit. A local relative-link check over README, status, changelog, docs/01–12 and relevant screenshot/ADR pages found no broken local link **with all local files present**; excluded historical image links remain a publication-time concern. Production APK metadata from Phase 11D was not reverified or rebuilt in this audit.

## I. Remaining publication blockers

1. **Application behavior:** fresh TV cannot activate production shared writes through the current UI because `hasCurrentApprovedVideo()` remains required after Owner Review was retired. Resolve the policy/security design in a separate approved application change; do not silently bypass the check.
2. **Public content rights:** confirm permission to publish the PDF-derived catalog metadata and the original brand asset. Keep commercial PDF and media files out of Git. Preserve bundled font notices.
3. **Historical documentation:** decide whether to omit phase reports or repair their links to excluded images. Do not publish QR/PIN, personal/debug captures or third-party video frames.
4. **Release readiness:** confirm Google Cloud API-key restrictions for the actual release signing certificates, choose versioning/distribution path, and run physical phone/TV acceptance. These were not tested here.
5. **Repository policy:** choose visibility, license, local author identity and an owner-controlled GitHub remote before a first commit/push.

## J. Exact safe next steps for the owner

1. Decide the desired production owner/open/activation policy, including how a fresh TV can safely admit the first screened karaoke result. Request a separate implementation and security review; this audit changes no app behavior.
2. Decide private/public visibility and code license. Confirm catalog/brand publication rights; do not assume a code license covers third-party material.
3. Recapture current phone/TV images if needed. Never include an actual QR/PIN; redact or crop invitation details and exclude third-party video frames. Update the inventory for each new image.
4. Resolve historical report image links or omit those reports from the first baseline. Then prepare an explicit staging list from section E, inspect every staged path/diff, and perform a final secret scan. Do not add the remote or push until that review is complete.
5. Configure the intended repository-local Git author identity and create the owner-controlled remote only after the content and publication policy are approved. The first commit and push are separate owner-authorized actions.

**Validation performed:** Git status/count/ignore checks, source-path inspection, SHA-256 duplicate check, visual contact-sheet review, seven individual older Phase 4 images, bounded token-pattern scans, and local documentation-link checks. **Not run:** Flutter/TV tests, APK builds, installations, emulator/physical-device tests, credential validation, staging/commit/push.
