# Changelog

## Phone 1.0.12 and TV 0.5.9 — Device-acceptance pre-release (2026-12-31)

[GitHub pre-release and downloads](https://github.com/EY-J/K-OKE/releases/tag/koke-2026.12.31-rc1).

- Switched Phone and TV typography to bundled Kanit. Phone uses Font Awesome Classic Solid with an outlined heart for unfavorited songs. Refined the welcome and consent screens, navigation cards, search results and states, and TV pairing instructions.
- Improved the Phone Songbook and Connection modals, invitation presentation, and QR and PIN flow feedback. The Connection screen shows pairing and reconnect status, preserves nickname editing, and uses the existing scan and upload paths.
- Added local My Library search and refined Favorites, Recently Played, Queue and Remote controls. Song rows preserve confirmation and independent Favorite and swipe-to-delete actions.
- Expanded offline Songbook v7 to 52,601 songs with verified artist classifications and permanent numbering. Regional entries are included in the OPM tab. Catalog preparation uses a background isolate and batched SQLite writes, with completed imports skipped.
- Added the Live UI workflow, including TEST Phone detection and direct attachment fallback for Hot Reload.
- Both original Release signatures, APK versions, required assets and the packaged Songbook passed verification. The audit passed 104 Phone and 87 TV tests. Physical-device acceptance is pending.

## Phone 1.0.11 - First-launch onboarding

[GitHub pre-release and download](https://github.com/EY-J/K-OKE/releases/tag/koke-2026.12.25-rc2).

- Added a three-page tour after legal consent on the first launch of a fresh installation. Swipe, tap Next, finish with Get Started, or tap Skip. Existing installations keep their usual startup flow.

## Phone 1.0.10 and TV 0.5.8 - Device acceptance pre-release (2026-12-25)

[GitHub release and downloads](https://github.com/EY-J/K-OKE/releases/tag/koke-2026.12.25-rc1).

- Invite a Singer lets a connected phone show or share the TV's current QR invitation, display the separate Shared PIN and expiry, and renew an expired QR. Guests use the existing Scan TV QR or Upload QR Code flow.
- Updated the Phone Connection actions, added shared press/hover/keyboard-focus feedback and subtle ripples, and standardized Phone typography on Inter with system text scaling.
- Simplified the Phone consent welcome dialog and preserved access to both complete policies and existing agreements.
- Updated TV consent, added paginated Privacy Policy and Terms of Use readers with D-pad navigation, and moved external links and deletion information to the support screen. Simplified the Join guide and footer.
- Refined loading placeholders and transparent launcher icons in both apps.
- Automated TV session tests confirmed that a guest joining via a renewed invitation receives the current queue during simulated playback without sending a playback command. Live multi-device playback and TV reader navigation still require acceptance testing.

## Phone and TV loading skeletons (2026-12-19)

- Refined the existing Phone shimmer for startup, Discover/Trending, search and local library rows, with dark/light theme colors, matching sizes and reduced-motion behavior.
- Keep displayed cached content available during refreshes. Replace placeholders immediately when content arrives, and scroll library placeholders on short screens.
- Add TV Join skeletons for initial session-listener startup, preserving the normal closed or unavailable state after completion or failure. Stage playback remains outside this presentation.
- Eleven focused Phone tests, targeted analysis, and ten TV Join/retry JVM tests passed.

## Phone and TV launcher icons (2026-12-19)

- Added a high-resolution transparent K-OKE microphone, equalizer and gold-orbit symbol for both apps' legacy and adaptive launcher icons.
- Generated all five density variants with transparent backgrounds and adaptive mask-safe placement. Preserved the original logo, Phone header artwork and TV launcher banner.
- Validated PNG dimensions, transparency, identical Phone/TV resources, adaptive resource references and generator syntax. Launcher acceptance on devices remains pending.

## Phone consent modal (2026-12-18, local preview)

- Present first-use and renewed consent in a compact, scrollable dialog with the existing policy readers and versioned agreement.
- Add Not now with a restricted startup screen and re-prompt on reopening; maintain the currently accepted version and legal settings entry.
- Six focused tests and targeted analysis passed. The signed Phone preview was installed in place and visually checked; the previous public release is unchanged.

## Documentation cleanup (2026-12-18)

- Retained the current user/developer guides, protocol and database specifications, legal documents, source provenance, essential evidence and ADRs.
- Removed 98 superseded or duplicate reports from the active documentation tree. Redirected historical links to the published immutable Git revision and refreshed current build and security guidance.
- No application functionality changed.

## Device installation and emulator recovery (2026-12-18)

- Installed the published TV Release 0.5.7 on the physical Xiaomi Android TV and verified launch.
- Diagnosed zero-byte writable userdata overlays from earlier disk damage. Rebuilt the owner-approved Television_1080p and Test_Phone_1 overlays from their intact base images without creating new AVDs.
- Installed and launched TV 0.5.7 and Phone 1.0.9 on the recovered AVDs, with no immediate crash entries, and restored the emulator bridge. Older emulator user data was unavailable; Test_Phone_2 remains unrepaired.
- Device pairing, playback and audio acceptance remain pending for the latest release.


## Recovered device acceptance candidate (2026-12-18)

- Published Phone 1.0.9 and TV 0.5.7 with original Release keys; both APK signatures, legal assets and GitHub upload checksums verified.
- Restored the D: single-repository workflow, portable signing helper, and Windows Phone Gradle build reliability.
- Physical-device testing remains pending.

## Phase 18A workspace and public contact, 2026-12-17

- Consolidated the recovered Phone and TV source through Phase 17C into the permanent Windows checkout with independent Git history.
- Added the approved contact to the policies and both in-app legal screens. Synchronized offline copies and advanced the policy version to require renewed consent. Complete TV-side deletion and request fulfillment remain open.
- Kept existing release downloads and ignored local review artifacts. No APKs were built or published in this phase.

## Phase 17C TV player-overlay correction, 2026-12-17

- Kept normal Stage playback full-screen and player-only. Menu now pauses the current song before showing the existing TV queue in place of the player; Retry and Skip likewise appear only when the player is removed after failure. Closing Menu resumes the same song only when it was previously playing.
- Returned Phone Remote and automatic playback commands to the visible player before execution and deferred IFrame load/play until its view is attached, preventing hidden playback. Existing queue authority, native player controls, Phase 17A consent, and Phase 17B Made for Kids checks remain in place. Focused Stage JVM tests and Kotlin compilation passed. No APK was built or installed; device behavior remains untested.
- Found unrelated local D: corruption in tracked source/test blocks, the Git object store, and Gradle cache during validation. Restored exact tracked copies of the affected files needed to compile; separate drive/Git repair is still needed.

## Phase 17B TV Made for Kids safeguard, 2026-12-16

- Required an explicit non-Made-for-Kids result from the TV's independent YouTube status lookup for queue admission. Missing, malformed, or designated Made for Kids status now fails closed.
- Rechecked status asynchronously before player loads and restored cues so previously queued videos cannot bypass the safeguard. Added focused parser and dispatch regression tests; 30 targeted TV JVM tests passed. No APK was built or installed.

## Phase 17A privacy, terms and consent source work, 2026-12-15

- Added draft local Privacy Policy and Terms of Use with Phone and TV offline copies. Added explicit versioned agreement gates before Phone features or TV server/player startup, plus in-app legal access and external YouTube/Google links.
- Added confirmed Phone-only deletion of Favorites and cached/hidden Recently Played rows, draining pending cache writes first, without touching Songbook, immutable review decisions, other TV members, or shared queue data. TV-side/offline deletion and the required public owner contact remain publication blockers. Focused Phone tests and analysis and TV consent tests/compilation passed; no APK was built or installed.

## Phase 15 local Release reliability acceptance, 2026-12-15

- Tested the existing Phone 1.0.8 and TV 0.5.6 Release installations without rebuilding or reinstalling. The saved Phone remained connected to the open TV session. With an initially empty queue, two disposable karaoke submissions entered TV-owned playback; the first completed naturally and the second started automatically on TV and appeared as current on Phone.
- Disabled only the Phone emulator's Wi-Fi and mobile data for about 24 seconds, confirmed the TV endpoint was unreachable, then restored both. Phone returned to Connected, retained the authoritative queue state, and Remote pause/resume worked on a disposable replay. Stopped the replay and removed its three new play-history records; older Favorites/history and the original empty queue remained.
- Fresh QR/PIN pairing was deferred to preserve the sole Release Phone's saved pairing. Successful TV verification HTTP status is not emitted by existing Release diagnostics, so direct response evidence remains unavailable. No safe playback failure existed for Retry/Skip recovery. Focused logs showed no fatal, SQLite, WSS, revision, or verifier error; nonfatal WebView subresource and emulator WebGPU warnings did not prevent playback. Physical devices, invitation expiry, negative security cases, exact reconnect timing, and API request counts remain open. No app source, APK, version, installation, or publication changed.

## Local Phone 1.0.8 and TV 0.5.6 presentation acceptance, 2026-12-15

- Advanced only Phone to 1.0.8/code 9 and TV to 0.5.6/code 7, then built one signed Release APK per target. Phone SHA-256: `8B735ED2C33234CE1FECD60AD65649342BA4CD9B862E0F54551C2679C83552F1`; TV SHA-256: `A42E447731DD64FF6F2C68489F0601D4EA699EB5116BEF535337B8D65E9A796E`. Both APK signatures verified and matched the respective installed Release certificates.
- Updated the existing Phone and TV emulators in place; original first-install times, saved Phone pairing/nickname, Favorites, and emulator forward remained. Add to Queue, Phone Queue, and TV Menu Queue showed `The Final Countdown` and `Europe` separately for two artist-first results; TV admitted and played the first and queued the second. Phone Remote pause/resume, full-screen player-only picture, and native controls worked; the owner confirmed audible audio. No fatal, SQLite, WSS, or queue error appeared in the focused process logs. One nonfatal TV WebView subresource warning did not stop playback.
- Prior focused source tests cover other title patterns; these were not all repeated on the installed Releases. Direct HTTP verification response, fresh QR/PIN pairing, Retry/Skip, natural completion, private-database integrity, and physical devices remain untested. The APKs are local; no Git publication occurred.

## Song presentation source validation before local Release, 2026-12-15

- Corrected display-only title selection in Add to Queue and Phone/TV Queue views. The former search-query prefix rule could treat the artist in `Europe - The Final Countdown` as the song. Confirmed Songbook pairs for Europe, a-ha and Lady Gaga now resolve in either order; structured metadata takes priority, recognizable video labels are removed, and ambiguous titles remain unsplit. Add confirmation and queue rows show the song first and one artist-or-singer line underneath. Original YouTube and queue metadata remain unchanged.
- Final focused Phone runs passed 54 distinct tests; targeted Flutter analysis found no issues, TV presentation JVM tests passed, and TV rejection tests confirmed unverified, unauthorized and revoked adds remain rejected. No APK was built or installed; Release runtime acceptance remains pending.

## Release karaoke integration acceptance, 2026-12-15

- Tested installed Phone 1.0.7/code 8 with TV 0.5.5/code 6 on the existing emulators. Search, queue admission through the source-confirmed TV verification path, Phone/TV queue synchronization, reorder, removal, paused waiting estimates, Remote pause/resume/skip, player-only Stage picture, native YouTube controls, and saved-session reconnect worked. Existing Songbook, Favorites, Discover and Connection screens opened without data changes.
- Found a presentation defect: Add to Queue dialogs for artist-first results showed the artist alone as the song (`Europe`, `A-Ha`, `Lady Gaga`), while some queue text retained raw video descriptors. Audio, live API request counts, natural completion, deliberate network interruption and physical-device behavior remain untested. No application source, APK, installation, or public release changed.

## Local Phone Release 1.0.7 Upload QR acceptance, 2026-12-15

- Added an outlined `Upload QR Code` action to the existing Phone scanner. A single Android system-picked image is decoded locally with `mobile_scanner`; camera and image results use the same invitation validator and unchanged PIN/certificate-pinned WSS join flow. Invalid, expired, empty, unreadable, and ambiguous multiple-QR images are handled without pairing. The temporary Android picker cache file is removed after analysis. Debug JSON paste remains Debug-only.
- Nine focused scanner tests and targeted Flutter analysis passed before the Release build. Phone 1.0.7/code 8 built with the existing Release signer; the APK SHA-256 is `FB4097F571A74BCAE1A71C42D7F711CB1B6D02015A9D1CA0801436176607EF25`. Its signature verified and matched installed Phone 1.0.6; an in-place update on existing `Test_Phone_2` preserved the original install timestamp. TV 0.5.5 on `Television_1080p` and the emulator bridge remained unchanged.
- Release Photo Picker decoded a fresh TV QR screenshot, opened the normal guest PIN prompt, and completed authentication: Phone showed Connected and TV showed 01 connected phone. Camera preview, picker cancellation, non-QR return, and expired-QR rejection were also observed. Temporary QR/PIN images were removed. Invalid and multiple-QR runtime cases, deliberate pin-mismatch rejection, extended reconnect, queue/playback, and physical-device acceptance remain open. No TV build or public publication occurred.

## Release manual-pairing investigation, 2026-12-15

- Confirmed that Phone Release 1.0.6 has no supported manual invitation JSON/address entry: `Paste Invitation JSON` and its handler are Debug-only. The existing emulator forward and host TCP endpoint remained reachable. Stopped before QR decoding or pairing as requested; Release authentication remains unverified. No source, APK, installed data, or public release changed.

## Release integration attempt - Phone 1.0.6 + TV 0.5.5, 2026-12-15

- Verified existing AVD roles, installed Release versions, pulled-APK SHA-256 hashes, and Release certificates. Phone camera permission and virtual-scene preview worked; the earlier blank scanner was not reproduced. The emulator camera could not see the TV QR, and emulator/ADB instability stopped the attempt before Release pairing. Restored the existing `18766 -> 8766` forward after the TV app restarted. Pairing, queue, Remote, playback/audio, and reconnect remain unverified. No source, APK, installed app data, or public release changed.

## Local Phone Release 1.0.6 Favorites connection repair, 2026-12-15

- Bumped only Phone `com.koke.mobile` to 1.0.6/code 7. Songbook now borrows the shared catalog database handle in production; closing Songbook no longer closes the handle used by Favorites. The first local 1.0.6 build used a separate handle and exposed Android `SQLITE_BUSY` during catalog loading; that implementation was corrected before the final signed build. No schema migration or Favorites data rewrite was added.
- Nine focused My Library tests and targeted Flutter analysis passed. The final signed APK at `mobile_app/build/app/outputs/flutter-apk/app-release.apk` has SHA-256 `20FEC5C60DEB2D4691D504822EAD01ABF4B78D0656FCA61348D6782F555B0495`; its Release certificate matches the installed 1.0.5 certificate. `adb install -r` on existing `Test_Phone_2` preserved Android's original first-install time. Songbook-initiated search Favorite, a Discover pick, manual-search Favorite, My Library retrieval, restart persistence, and disposable Favorite removal passed on the final installed APK. The Discover source could not be independently confirmed from the Release UI. Direct private-database integrity/review-timestamp checks and physical-device acceptance remain untested; no TV build or publication occurred.

## Unreleased - Phone Favorites database-handle fix, 2026-12-15

- Isolated Songbook catalog connections so closing Songbook no longer closes the Favorites database handle. The catalog schema, data, timestamps, and YouTube metadata lifecycle remain unchanged.
- Reproduced the failure on the installed Phone 1.0.5 emulator. Nine focused library tests and targeted Flutter analysis passed. No APK was built or installed; runtime acceptance of the fix remains pending.

## Local emulator acceptance - Phone Release 1.0.5, 2026-12-15

- Updated the existing `Test_Phone_2` Release-signed Phone 1.0.3/code 4 in place to 1.0.5/code 6 after matching installed and new certificate fingerprints. Android retained the original first-install time and the app launched without a K-OKE fatal crash in the focused crash buffer.
- The first Songbook-initiated search-result Favorite tap displayed `Unable to update Favorites` and did not save. After restart, disposable Discover and ordinary search Favorites saved and appeared; the Discover Favorite survived restart, and both disposable entries were removed. The initial error's cause remains unknown.
- First and repeated search results rendered, but Release request counters were unavailable, so API savings were not measured at runtime. TV 0.5.5 and the secure emulator bridge were available; the Phone Release QR scanner had a blank emulator camera preview, blocking pairing and downstream Queue/Remote/playback checks. No source, APK, TV installation, existing user data, or publication was changed. The earlier pre-installation blocker entry below is historical.

## Local acceptance check - Phone Release 1.0.5, 2026-12-15

- Reverified the existing signed APK's package, version, checksum, and Phone Release certificate. The existing `Test_Phone_2` AVD reached ADB `unauthorized` after a data-preserving cold boot, so installed signature compatibility and runtime behavior could not be checked. No APK installation, app-data clearing, source change, live YouTube call, TV change, or publication occurred. Manual ADB authorization remains the acceptance blocker.

## Unreleased locally - combined Phone Release 1.0.5, 2026-12-15

- Bumped only Phone `com.koke.mobile` to 1.0.5/code 6 and built one signed Release APK containing the Phase 14 Favorites timestamp repair and completed search cache, Queue duration reuse, and YouTube quota handling. The combined local fixture measured 23 to 8 HTTP requests (65.2% fewer) for that fixture only.
- Verified package/version, APK v2 signature, and the existing Phone Release certificate. APK: `mobile_app/build/app/outputs/flutter-apk/app-release.apk`; SHA-256 `CB935D64E998F956ECB8DB2D604B14F2176AEBA5E44C1067CD6ED6B24D3C0ECD`. No emulator was running, so installed Phone certificates and Release runtime behavior were not checked. No installation, TV build, or publication occurred.

## Unreleased locally - Phone YouTube quota management, 2026-12-14

- Added bounded, process-local, privacy-preserving counters for actual search/detail HTTP attempts by purpose, cache reuse, coalescing, retries and quota responses. The counters do not measure Google Cloud project-wide quota.
- Distinguished daily quota exhaustion from short-term rate limits and credential errors. The affected endpoint pauses through the appropriate cooldown; Discover persists its daily pause until Pacific midnight while retaining its six-search budget and cached/offline results. Manual search stops extra query variants after a confirmed quota error. TV verification is unchanged.
- Targeted analysis and 43 local-fixture Flutter tests passed. No APK was built or installed; Cloud quota and policy acceptance remain unverified.

## Unreleased locally - Phone Queue duration reuse, 2026-12-14

- Moved Queue duration reuse into a Home-owned, process-local cache: 24-hour TTL from retrieval, 500-entry LRU, exact video-ID keys, missing-ID batches of at most 50, and overlapping-request coalescing. The existing Phone search detail response can seed valid durations. Queue waiting estimates still use current TV queue/playback state; unknown and failed durations remain unknown and retryable.
- Local HTTP fixtures measured five unchanged Queue openings at 5 duration requests before reuse versus 1 after (4 avoided), and three identical concurrent openings at 3 versus 1 (2 avoided). Focused tests passed. No APK was built or installed.

## Unreleased locally - Phone search request reuse, 2026-12-14

- Added a 15-minute, at-most-50-entry in-memory LRU cache for successful nonempty Phone karaoke search results and bounded coalescing for identical in-flight searches. Case and whitespace variations share results; punctuation and original YouTube request behavior remain intact. Empty results and failures are retried normally, and cache reads do not renew YouTube retrieval timestamps.
- Local HTTP scenarios dropped from 9 `search.list` and 9 Phone `videos.list` requests to 4 and 4, saving 5 of each. Focused search and metadata lifecycle tests passed. TV verification, SQLite, versions, and app data are unchanged; no APK was built or installed.

## Unreleased locally - TV 0.5.5 player-only Stage, 2026-12-12

- Restored the full available, aspect-correct YouTube player area for normal Stage playback. Removed custom singer and UP NEXT presentation, Stage header/footer, side panel, navy frame, and excess padding. Native YouTube controls, TV Menu queue, and failure recovery remain. The thin-band and Phase 13B/13E Stage entries below are superseded presentation history.
- Built TV Release 0.5.5/code 6 and updated the existing Release TV emulator in place with a matching certificate and preserved data. Join, Phone reconnect, player picture, native controls, Menu queue and no immediate crash were checked; the owner confirmed audible emulator audio. Retry/Skip and physical TV were not tested. The APK is local and unpublished.
- Phone Release 1.0.4/code 5 contains the Phase 14 Favorites repair described below. It was built and signed but **not installed** because the running Phone 1.0.3 app uses a different Debug certificate. The older public `koke-2026.12.08-rc2` still contains Phone 1.0.2 and TV 0.5.3.

## Unreleased - Phase 14 Phone Favorites, 2026-12-12

- Passed cached online Discover metadata retrieval times into new Favorites so current YouTube details are not immediately scrubbed as unknown age. Expired or unverified details still follow the 30-day lifecycle.
- Made Favorite inserts transactional and duplicate-safe without replacing the original favorite timestamp. No database migration or UI redesign was needed.
- Added focused persistence, duplicate, online-cache timestamp, and lifecycle checks. Phone Release 1.0.4/code 5 built with protected signing; in-place installation on the sole running Phone emulator was blocked by its existing Debug certificate.

## Unreleased - TV Stage header and footer bands, 2026-12-12

- Replaced the temporary Stage queue overlay with a compact, always-available header indicator showing only the immediate next song title. The current singer badge also sits in the header; a thin matching footer and centered aspect-fitted YouTube player complete the layout. Empty queues show no UP NEXT indicator.
- Removed the Phase 13E timed queue reminders and right-side queue card from the current Stage presentation. Queue authority, Menu queue, playback and recovery actions remain in place. All 9 focused Stage presentation tests and one key-safe TV Debug build passed. A matching release-signed build was subsequently installed as an update on the existing TV emulator and reopened; Stage playback was not visually checked.

## Unreleased - Phase 13E compact Stage UP NEXT, 2026-12-12

- Replaced the temporary three-song Stage card with a compact square-corner card showing only the immediate next song and its authenticated singer or clean artist. Removed the row numbers and requester fallback; the full upcoming list remains in the existing TV Menu.
- Added one-shot reminders from measured IFrame playback progress at song start, halfway and the final 30 seconds. Nearby milestones combine, paused playback does not trigger them, and queue changes update the card without stacking. The six-second slide now has a subtle fade; the card stays outside the player in the clear right rail.
- All 16 focused Stage presentation JVM tests passed. No APK was built or installed; rendered TV playback and animation remain to verify.

## Unreleased - Stage Mode video-first refinement, 2026-12-10

- Removed the permanent Stage side card and enlarged the aspect-fitted player. Song/singer text uses the clear space above the player; the three-song queue retains its six-second rightward slide in a narrow clear rail, with singer/requester labels in place of artist metadata. Menu queue details and retry/skip remain available outside the player.
- Kept the official YouTube player unobstructed to meet its embedded-player rules. Stacked Retry and Skip vertically for the narrow rail and kept the label visible on wide TVs. All 10 focused Stage tests and the final TV Debug APK build passed; no installation or rendered-device check was performed.

## Unreleased - Phase 13C YouTube metadata lifecycle, 2026-12-09

- Separated permanent K-OKE review decisions from temporary YouTube video associations in Phone catalog schema 16 and TV eligibility schema 2. Legacy free-text review notes/reasons of unknown provenance were removed with owner approval; decisions, reviewers and original times remain. Added bounded, batched `videos.list` refresh and 30-day expiry handling without introducing per-song TV approval.
- Preserved Favorite selections and Recently Played timestamps when details become unavailable. Swiping a history entry away removes its cached metadata; online recommendation exposure keys and Discover/Trending caches now expire. TV history and long-lived queue metadata are scrubbed, and expired session history files are removed. Phone SQLite cleanup uses secure deletion and a WAL checkpoint.
- Active revocations remain enforced while their associations are valid. After an association expires, a returning video is a new candidate that must pass independent TV verification. Historical video-specific revocations cannot be guaranteed indefinitely. Focused Phone tests (28), TV JVM tests (35), and Flutter analysis passed. Both key-safe Debug APKs built; neither was installed or published. Physical-device verification remains pending. See [ADR-033](docs/adr/ADR-033-youtube-metadata-lifecycle-and-open-karaoke.md).

## Unreleased - Phase 13B TV Stage player separation, 2026-12-09

- Moved Stage Mode's Now Playing/singer display, recovery controls, temporary queue, and Menu queue list into an information region beside the official YouTube player, or below it on narrow screens. The player remains aspect fitted and has no K-OKE child overlays; the side region clips the queue slide animation.
- Kept TV-owned queue and playback behavior, official player controls, the six-second queue display timer, and retry/skip callbacks. All 14 focused Stage, queue, and playback-driver JVM tests passed, and one key-safe TV Debug APK built. The APK was not installed; live device inspection is still needed for bounds, picture, sound, focus, and player controls. Other YouTube policy findings are outside this phase.

## Unreleased - Phase 12I debug invitation paste, 2026-12-09

- Restored the clearly labeled Debug-only "Paste Invitation JSON" action from the existing emulator path. Malformed or expired JSON stays editable in the dialog; valid JSON continues through the normal saved-pairing check, shared PIN and certificate-pinned WSS join. A joining indicator now appears during connection.
- Focused paste and Connection modal tests passed, Flutter analysis found no issues, and one Phone debug APK was built. It was installed only on matching debug-signed Phone 1; Phone 2's release app and TV 0.5.4 were untouched. After owner-approved unpairing of Phone 1's obsolete saved TV pairing, emulator acceptance passed for PIN-authenticated joining, search, queue submission, TV playback, Remote pause/resume, online revocation, credential clearing, rejoin, and same-session reconnect. Two-phone isolation and physical-device testing remain pending.

## Unreleased - Phase 12G pairing recovery and TV-local phone revocation, 2026-12-08

- The Phone now leaves the reconnecting state after an unreachable saved TV, preserves its encrypted pairing, and reuses existing membership on a same-session QR retry.
- A revocation event from the original certificate-pinned TV securely removes only the affected Phone's pairing. Manage Phones now supports confirmed TV-local revocation of online and offline paired phones without changing other participants.
- Documented that the physical Phone-to-TV-emulator LAN relay must remain running; a stopped relay was the observed connection blocker. Increased companion QR rendering resolution after its 960-pixel image failed a live round-trip check; the replacement QR and pinned WSS probe passed. Bumped Phone to 1.0.3/code 4 and TV to 0.5.4/code 5. Focused tests, Flutter analysis and signed release builds passed; physical acceptance remains pending.

## Phase 12F - automatic shared-session expiration, 2026-12-08

- Added one encrypted, TV-authoritative activity timestamp shared by all phones and a 24-hour idle limit. Actual playback keeps the session active; background heartbeats, reconnects and invitation rotation do not.
- On confirmed expiry, the TV atomically replaces its session and member credentials, clears the old queue, records the expired session ID for offline reconnection, and generates a fresh QR and guest PIN.
- Connected and returning offline phones clear the expired pairing only after a matching `SESSION_EXPIRED` from their original certificate-pinned TV. Switching to a different TV still requires Unpair; local Favorites and history are retained.
- Added focused boundary, socket and phone identity tests and [ADR-031](docs/adr/ADR-031-session-inactivity-expiration.md). Bumped Phone to 1.0.2/code 3 and TV to 0.5.3/code 4. Physical-device acceptance remains pending.

## Unreleased - Phase 12E physical Phone to TV emulator bridge, 2026-12-08

- Added a laptop-only LAN TCP relay and temporary companion QR for testing a physical Phone against the TV emulator. The original emulator QR and phone-emulator ADB route remain available; physical TVs still use direct LAN WSS.
- Added an administrator helper for a narrowly scoped Windows Firewall rule and updated developer troubleshooting. The relay preserves the TV's TLS, certificate pin, guest PIN and V2 join protocol. Local pinned WSS checks, a live physical Phone-to-TV-emulator join, and reconnect after reopening the Phone app passed. A real physical TV remains to be tested.

## Phase 12D - TV Owner PIN retirement, 2026-12-08

- Removed TV Owner PIN setup, prompts, persistence access, and administration entry points. The TV continues to open a genuinely fresh V2 session automatically and requires the six-digit guest PIN for each new QR join.
- Added a TV-local reopen action for healthy, intentionally closed sessions; corrupt state stays closed. Manage Phones now lists paired devices without unprotected Revoke or End actions. Existing revocations and all guest authentication, TV video checks, and queue security remain in effect.
- The TV's **New Invitation** action now durably changes both the QR and six-digit guest PIN while retaining existing paired phones. Automatic QR expiry still rotates only the QR.
- Bumped TV to 0.5.2 (code 3). The Phone app and published Phone/TV release assets are unchanged. See [ADR-030](docs/adr/ADR-030-owner-pin-retirement.md).

## Phase 12C — GitHub release text and public download presentation, 2026-12-08

- Corrected the Phone 1.0.1 + TV 0.5.1 pre-release title and description using UTF-8 text and ASCII punctuation. Kept device-acceptance status, API access notes, both download links, installation guidance, and physical-device limitations.
- Updated the public Phone/TV installation guides to the current release and simplified the README download section. The optional checksum asset and both signed APK assets remain unchanged. No application code or version was changed, and no APK was rebuilt or installed.

## Phase 12B — versioned Phone and TV device-acceptance pre-release, 2026-12-08

- Bumped Phone to 1.0.1 (code 2) and TV to 0.5.1 (code 2) so production-signed code-1 installations can update in place. Package IDs and production signing certificates are unchanged.
- Built both versioned release APKs with the protected signing scripts. Phone SHA-256: `cc60c37e90572e846343f87346d594bbce50acd26e9b0d9b2b01e936c9921a74`; TV SHA-256: `040207d57f0ff5fd17ec1dc10422c878d6cdfb2568eea0b24c87991322f44135`. The new device-acceptance pre-release is [koke-2026.12.08-rc1](https://github.com/EY-J/K-OKE/releases/tag/koke-2026.12.08-rc1). Physical playback and audio remain unverified; neither APK was installed during preparation.

## Phase 12A — YouTube API production access diagnostics, 2026-12-08

- Confirmed the Phone production failure was a Google Cloud Android-app restriction that allowed its debug certificate but omitted the release certificate (HTTP 403 `ACCESS_DENIED`). After the owner corrected that entry, controlled Phone `videos.list` and `search.list` requests returned HTTP 200. The owner also updated the separate TV key restriction; a controlled TV release-identity request returned HTTP 200.
- Phone YouTube errors now distinguish structured access, Android-app, API-service, disabled-service and quota failures without exposing keys. TV video eligibility remains fail-closed and logs only bounded HTTP status/reason categories. Ten focused Phone tests, five focused TV JVM tests and Flutter analysis passed. Both signed release APKs built and passed signer/package/hash checks; neither was installed. Physical-device verification remains pending; artifact details are in the Phase 12A report.

## Unreleased — Phase 11H public product presentation, 2026-12-05

- Rewrote the public README as an Android Phone/TV karaoke product page with actual pre-release APK links, installation, QR joining, FAQs and support paths. Simplified the eight linked user guides and added a user-only documentation index; current automatic TV session opening and single-TV phone pairing are reflected.
- Preserved the obsolete contributor guide in ignored local owner notes, removed its public root copy, and kept developer reports outside the public guide index. Application source, tests, signed APKs and GitHub Release assets were not changed.

## Unreleased — Phase 11G repository cleanup, 2026-12-05

- Removed 237 documentation screenshot PNGs from the local working tree, including the two images previously tracked in Git, plus the screenshot-only inventory and gallery files. The current source tree retains the 23 official Phone/TV branding and launcher images needed for builds. Git history and the existing device-acceptance APK release were left intact.
- Replaced the README image gallery with written documentation navigation and Xiaomi Mi TV Stick installation guidance. Removed dead image links, filename inventories, stale screenshot placeholders and a screenshot-only historical audit section while preserving substantive tutorial and test observations. Scoped `.gitignore` to documentation captures and emulator data without ignoring application PNG assets.
- Audited all 28 Phone and 17 TV test files. No exact duplicate, unused fixture, or demonstrably obsolete test was found, so all 45 files remain. No production code, test infrastructure, signing or APK content changed. See [Phase 11G report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/111-PHASE-11G-REPOSITORY-CLEANUP.md).

## Phase 11F.3 GitHub source and device-acceptance pre-release, 2026-12-05

- Included the owner-authorized active Platinum Volume 59 catalog JSON in the reviewed Android source snapshot. Its exact bytes match the catalog inside the existing signed Phone APK. The owner also authorized distribution of the official K-OKE branding; the source PDF, unrelated assets, local credentials, and signing keys remain excluded.
- Repaired historical documentation links to excluded screenshots and retained only the two approved Phone screenshots. Prepared the existing signed Phone 1.0.0 and TV 0.5.0 APKs for a clearly marked device-acceptance pre-release without rebuilding either app. Physical-device testing and Google Cloud release-certificate API acceptance remain pending.
- Pushed reviewed initial commit `aa8fc15c12f78e57f7d87acd99b2c7433a2053e0` and the unused `koke-2026.12.05-rc1` tag normally to `EY-J/K-OKE`. Published a GitHub pre-release containing both signed APKs, `SHA256SUMS.txt`, notes, installation instructions and APK metadata; all six GitHub asset sizes and SHA-256 digests match local files. See [publication report](docs/110-PHASE-11F3-GITHUB-PUBLICATION.md). No application data was cleared and no APK was installed.

## Unreleased — Phase 11F.2 publication preparation, 2026-12-05

- Configured the empty public `EY-J/K-OKE` repository as local `origin` and prepared ignored, named Phone/TV release assets with checksums, metadata, installation instructions and draft notes. Both APKs passed package, signature and external JKS certificate checks.
- Updated current installation/Git documentation and Git exclusions for PDF-derived catalogs and local release assets. Public commit, push and pre-release remain on hold because the Phone APK embeds the unapproved Platinum catalog, a public source clone would miss that required asset, and historical documents still link to excluded screenshots. No application behavior or APK content changed.

## Unreleased — Phase 11F.1 single-TV pairing enforcement, 2026-12-05

- Blocked QR joins to a different TV ID or session ID before socket or credential replacement; preserved same-session reconnect and required manual Unpair to switch, including while offline.
- Kept unreadable encrypted pairing data fail-closed, retained ended/expired/rejected pairings until explicit Unpair, showed an Unpair recovery path, and serialized local credential writes/deletes so late connection work cannot restore a manually removed pairing. Fifty-two focused phone tests and Flutter analysis passed. Built and verified the signed `com.koke.mobile` release APK; physical-device acceptance remains pending. No APK was installed.

## Unreleased — Phase 11E.2 emulator connection verification, 2026-12-05

- Restored the emulator-only ADB bridge to the TV's real V2 listener (`18766 -> 8766`), enabled the existing current-user bridge autostart monitor, and verified a fresh QR against the TV certificate through pinned WSS. Both phone emulators joined; one resumed from its saved credential after restart. No production transport, authentication, PIN, or TV authority behavior changed.
- Disabled autocorrection, suggestions and smart punctuation in the debug-only QR paste field so emulator test input preserves invitation JSON. The normal camera scan path is unchanged.
- Focused phone tests (42) and TV join/socket tests (33 passed, 1 skipped) passed; Flutter analysis passed. Built and installed the mobile debug APK on both emulators. Built the signed mobile release APK and verified both release APK signatures/package identities. Physical-device acceptance remains pending; see [Phase 11E.2](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/108-PHASE-11E2-CONNECTIVITY-VERIFICATION.md).

## Unreleased — Phase 11E automatic TV session readiness, 2026-12-04

- A genuinely fresh TV now opens its V2 session, shared guest PIN and ten-minute QR automatically, then activates the persistent TV authority only when pinned WSS and TV validation infrastructure are ready. Corrupt or previously ended session state stays closed. The obsolete playback-activation action is removed; Owner PIN remains required for privileged reopening, session end and phone revocation.
- Production open-karaoke queue adds now use independently fetched TV YouTube availability and snippet metadata, reject unknown/ambiguous/unavailable or revoked videos, and ignore phone-supplied descriptions for eligibility. Verification runs off the synchronized socket hub; existing authenticated revision, replay, queue and playback protections remain.
- Forty-five focused TV JVM tests passed. The local TV API configuration and release signer validated; the key-safe signed TV production APK built and passed APK signature/package inspection. No APK was installed. Physical-device and live release-key acceptance remain pending; see [Phase 11E](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/107-PHASE-11E-ACTIVATION-CORRECTION-REVIEW.md).

## Unreleased — Final GitHub pre-publication audit, 2026-12-03

- Traced the TV's PIN-protected session/activation workflow and documented the fresh-install production shared-write blocker left by the retired Owner Review UI. No application or security code changed.
- Reviewed all 230 historical screenshot PNGs: two approved for the current Phone README, 25 needing recapture, 203 excluded; recorded seven exact duplicate pairs and visible historical QR invitations. Added a per-file inventory and Git-ignored unapproved captures plus seven older Phase 4 images without deleting them.
- Updated current user/developer guides and ADR-025's implementation note; recorded selective staging, content-rights, license and historical-link publication limits in [the final audit](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/106-FINAL-GITHUB-PREPUB-AUDIT.md). No tests, builds, staging, commit or push were performed.

## Unreleased — Phase 11D GitHub documentation preparation, 2026-12-03

- Added twelve source-checked reader/developer guides and a screenshot-publication checklist; reorganized README with navigation, installation, connection, architecture, compatibility, release records and documentation links. Preserved historical implementation reports and application code.
- Confirmed existing signed release APK metadata and signature schemes with Android SDK tools: phone 1.0.0/code 1, 72,351,860 bytes, v2; TV 0.5.0/code 1, 7,354,238 bytes, v1/v2. No rebuild or installation occurred. Google Cloud release-certificate restrictions and physical-device acceptance remain pending.
- Extended Git ignore coverage for additional private-key/service-account formats and local Node dependencies; sanitized personal machine paths in four historical Markdown files. The source text scan found no obvious Google API key or private-key block. Repository publication remains pending: zero commits/tracked files, no remote/author identity/license, and 230 historical screenshots require individual privacy/current-UI review before staging. The documentation records the current TV-local shared-write activation guard rather than presenting the requested no-activation behavior as implemented.

## Unreleased — release signing validation cleanup, 2026-12-02

- Fixed a PowerShell hashtable-enumeration exception after successful signing validation by taking a stable key snapshot before clearing in-memory values. Both existing local signers validated with exit code 0, with no password value in captured output. No APK was built or installed.

## Unreleased — local production signing integration, 2026-12-02

- Bound the two existing external JKS paths and aliases through a local release-signing helper. Its masked setup stores each password as a Windows DPAPI file outside Git; validation and builds use the existing environment-variable and key-safe script paths. No password file or APK was created in this change.
- Strengthened both release signing guards to verify the JKS store password, private-key alias, and key password without logging credentials. Added `*.dpapi` to Git ignore rules. Debug signing and product behavior remain unchanged.
- Both release guards rejected invalid test passwords with generic errors; mobile and TV debug task graphs excluded the release guard. Real-password validation awaits masked local setup.

## Unreleased — Phase 11C release preparation, 2026-12-02

- Added external, fail-closed mobile and TV release signing configuration and explicit `-Release` paths to the existing key-safe build scripts. Release builds require complete credentials and a keystore outside the repository; the TV production V2 test-write gate stays disabled. Debug signing and application behavior are unchanged.
- Expanded ignore rules for release credentials and generated local files, and documented signing, API certificate restrictions, version review, and deployment limits in README. No release credentials were generated, and no release APK was built or installed.
- Flutter analysis, eight focused YouTube API tests, and three TV write-gate tests passed. Both signing guards failed as expected without credentials, and both release task graphs included the guards. The repository still has no commit or configured local Git author identity.

## Unreleased — phone touch targets and responsive audit, 2026-12-01

- Enlarged Queue reorder/remove, Connection scan/unpair/nickname edit, Home theme, and My Library action hit areas to at least 48 dp without changing their actions or the surrounding design. The phone theme now gives icon buttons a 48 dp minimum hit area across Search, Songbook, navigation, and other icon actions. Kept Queue controls separated and fixed within compact cards.
- Focused phone UI tests passed (107) across portrait, landscape, enlarged text, and existing keyboard cases; Flutter analysis and the final key-safe mobile debug build passed (207,783,002 bytes). The APK was not installed; physical-device usability remains unverified.

## Unreleased — phone skeleton loading, 2026-12-01

- Added one reusable, low-intensity shimmer for genuinely pending Discover, search, Songbook, Favorites, Recently Played, and first Queue/Remote snapshot content. Preserved cached rows, empty/error states, retry actions, existing request budgets, and connection status messaging. Animation pauses offscreen or in the background and honors reduced motion. The TV Join/Stage UI was unchanged because its inspected content did not need a placeholder.
- Ninety-eight focused Flutter tests plus one My Library loading test and Flutter analysis passed. One key-safe mobile debug APK built (207,784,025 bytes); not installed. Device visual and resource use remain unverified.

## Unreleased — Phase 11B targeted reliability work, 2026-12-01

- Bounded persisted TV queue command IDs to 256 while retaining per-participant sequence high-water marks, allowing queue edits beyond 4,096 commands without replaying old commands.
- Enriched the original TV playback-history entry when a valid IFrame duration arrives later, and sent an ordered history snapshot to connected phones. Replaced the TV listener's eight-attempt cutoff with a single capped retry that resets after startup succeeds.
- Serialized phone Recently Played cache writes, marked revisions saved only after successful storage, and added two bounded retries. The fresh-install V2 activation prerequisite remains unchanged after automatic approval review rejected a proposed eligibility-gate change; this remains a release blocker.
- Focused TV tests (24), focused Flutter tests (7), Flutter analysis, and both key-safe debug builds passed. No APK was installed.

## Unreleased — Phase 10 enhanced TV experience, 2026-12-01

- Removed the TV Join screen's Recently Played card at the owner's request. The existing playback history remains available to phones and to queue wait estimates. Eleven focused TV tests and the updated key-safe TV debug build passed; the APK was not installed.
- Added a TV-local upcoming queue information dialog with measured-duration FIFO wait labels; preserved the separate temporary Stage Mode queue overlay and all authority checks. The Join screen now shows up to three actual recent plays in a scrollable right column. Existing idle accent pauses with Activity visibility. Popular Songs is omitted because no suitable TV cache exists. Twenty focused TV JVM tests and one key-safe TV debug build passed; the APK was not installed.

## Unreleased — Phase 9 estimated waiting time, 2026-12-01

- Added a display-only approximate wait for a phone's own pending Queue entries, using authoritative TV queue order/current playback timing and one batched phone duration lookup for queued videos. Unknown durations and stale timing show an unavailable state; pause is explicit. A local display timer runs only while Queue is visible and playing.
- TV now publishes first known IFrame duration and material position changes (30 seconds) through existing playback snapshots, without per-second WebSocket traffic or queue reordering. Four estimate/parser tests, 29 Queue/Remote UI tests, two TV timing tests, 22 TV playback tests, Flutter analysis, and both key-safe debug builds passed. Neither APK was installed; live device verification remains pending.

## Unreleased — Phase 8 My Library, 2026-12-01

- Added a compact Discover entry to My Library, with phone-local Favorites and TV-authoritative Recently Played. Discover and karaoke search rows offer favorite hearts. Existing authenticated queue commands remain the only queue write path; source-only favorites open karaoke search to select an eligible video.
- Added phone catalog schema 14 for personal favorites and per-TV/session offline history cache. The TV records up to 50 playback instances only after a validated IFrame PLAYING event, deduplicates by playback ID, and atomically persists session-scoped history.
- Added authenticated V2 history request, initial snapshot and incremental added event through the existing guarded socket send path. Focused TV history and two-phone socket tests, 70 focused phone tests, and Flutter analysis passed. Final key-safe phone and TV debug builds passed; neither APK was installed. Actual phone/TV synchronization and UI remain unverified on devices.

## Unreleased — Phase 7 WebSocket backpressure protection, 2026-12-01

- Bounded the existing TV Java-WebSocket per-client outgoing frame queue to 256 KiB and 32 frames before each V2 application send. An overloaded client is disconnected without changing queue authority, message ordering, authentication, or recovery protocol; its saved member can resume to an authoritative snapshot. No application-level outbound queue or dependency was added.
- Focused TV tests covered ten-client ordered updates under one stalled transport, byte and frame-count pressure, and authenticated recovery. A 601.9-second ten-client loopback soak passed with one forced backpressure disconnect/recovery. Final focused run: 64 passed, 1 opt-in soak skipped. One key-safe TV debug APK built; not installed. No mobile source change or build. Actual TV WSS and physical-device resource behavior remain to be verified. Details: `docs/106-MULTI-PHONE-CAPACITY-STRESS-TEST.md`.

## Unreleased — Phase 6 production reliability hardening, 2026-12-01

- Kept phone saved-session reconnect attempts active after the former six-attempt cutoff, using capped exponential backoff and bounded jitter while existing credential, pinning, and session checks remain valid.
- Configured the existing TV WebSocket draft with an 8,192-byte incoming frame limit matching its application message ceiling. Added focused socket/join/idle/malformed boundary tests and an opt-in ten-minute ten-client loopback soak; no session or queue limits changed.
- The sustained test passed for 606.4 seconds with ten clients, a slow reader, queue operations, simulated song advances, ten authenticated reconnects, and snapshot convergence. Final focused TV run: 62 passed, 1 soak skipped; phone shared-session tests: 27 passed; Flutter analysis: no issues. One key-safe debug build per app passed; APKs were not installed. Device WSS, player, and physical-network validation remain pending. See `docs/106-MULTI-PHONE-CAPACITY-STRESS-TEST.md`.

## Unreleased — V2 multi-phone capacity investigation, 2026-12-01

- Added isolated loopback socket tests for 2, 5, 8, and 10 QR/PIN-authenticated clients, concurrent queue writes, overlapping add/reorder/remove, three-phone reconnect, expired invitation, forged proof, and foreign-request removal. Production code and limits were unchanged.
- Final focused validation passed: 17 TV socket JVM tests, 6 join-authority JVM tests, and 26 Flutter shared-session tests. Ten clients converged after 50 logical add requests within the existing 30-upcoming queue limit. See `docs/106-MULTI-PHONE-CAPACITY-STRESS-TEST.md` for measured latency and device-testing limits. No APK built or installed.

## Unreleased — responsive phone and TV layouts, 2026-12-01

- Scaled the Connection tutorial illustration to available phone width and height; kept pairing actions scrollable on short screens.
- Bounded the TV Join layout on large displays, sized its QR to leave room for the PIN on compact screens, and made the short right column scroll when owner actions and the guide cannot fit together. TV Owner PIN and Manage Phones dialogs now stay within available height.
- Expanded focused phone layout coverage to 320×568, 393×852, 430×932 and 800×360. TV policy tests cover 640×360 and 960×540 dp viewports (HD/FHD at 2× density), a capped 1920×1080 dp viewport, and fitted HD/FHD/UHD video frames. Sixty-five Flutter and 14 TV JVM tests plus Flutter analysis passed. Both key-safe debug APKs built; neither was installed.

## Unreleased — focused phone and TV runtime efficiency, 2026-12-01

- Avoided repeated Discover cache reads and rebuilds for fresh Trending Now data and successfully populated category pools; retained existing online refresh intervals, unavailable-source behavior, and six-search daily discovery budget.
- Stopped the TV's one-second Compose status poll while its Activity is stopped, with an immediate refresh on start. The V2 server and player behavior are unchanged.
- Fifty-eight focused Flutter tests, 39 focused TV JVM tests, Flutter analysis, and one key-safe debug build per app passed. Debug APK sizes increased by 954 bytes (phone) and 135 bytes (TV); no dependencies or assets were removed. APKs were not installed.

## Unreleased — compact mobile Queue cards, 2026-11-30

- Kept the compact green YOU badge beside the title; centered the queue number and right-side drag/delete controls against the song details, with a compact two-line title limit and consistent spacing. Stored singer metadata and queue commands are unchanged.
- Queue display now confirms either `artist - title` or `title - artist` against the offline Songbook when structured artist metadata is missing. It strips recognized video suffixes and exact provider names, preserves ambiguous pairs, and displays `Wham!` for the matched Last Christmas entry. Twenty-eight focused Flutter tests, analysis, and one key-safe mobile debug build passed. APK not installed.
- Queue cards now show the artist alone on the second line, without a “Karaoke” suffix; entries without a reliable artist omit that line. Focused tests, Flutter analysis, and the key-safe mobile debug build passed; APK not installed.

## Unreleased — combined Connection and singer card, 2026-11-30

- Combined the connected-state message and singer nickname into one card; shortened the existing pairing illustration without changing its artwork or animation.
- Kept Scan TV QR, Unpair, debug QR paste, and nickname Edit actions. Twenty-seven focused Flutter tests, Flutter analysis, and one key-safe mobile debug build passed. APK not installed.

## Unreleased — Connection singer profile card, 2026-11-30

- Replaced the plain Connection nickname row with a compact initials/profile card. Edit reuses the existing TV-backed nickname update and local preference storage with CANCEL/SAVE and duplicate-name feedback.
- Twenty-eight focused Flutter tests, Flutter analysis, and one key-safe mobile debug build passed. No APK installed.

## Unreleased — automatic singer assignment, 2026-11-30

- Removed the per-song singer field from Add to Queue. The TV now uses the authenticated phone's stored session nickname for both requester and singer; unconfigured phones must choose a nickname in Connection before adding.
- Legacy client-supplied singer fields cannot override the TV record. Existing songs retain their stored singer after a profile edit. Queue labels avoid repeating a matching requester and singer.
- Twenty-three focused TV JVM tests, 85 focused Flutter tests, Flutter analysis and one key-safe debug build per changed app passed. APKs not installed.

## Unreleased — TV Phase 3 singer display and playback recovery, 2026-11-30

- Stage Mode now shows the optional current-song singer. Failed playback presents TV-local Retry and Skip actions backed by the existing revisioned queue/player state machine; known temporary startup failures get one delayed retry.
- Added a subtle idle-header accent that respects the Android animation setting. Thirty-nine focused TV JVM tests and one key-safe TV debug build passed; APK not installed and device validation pending.

## Unreleased — Singer Profiles, 2026-11-30

- Added post-join nickname selection and Connection editing, backed by a local suggestion and TV-enforced, session-scoped uniqueness. Requester identity remains the authenticated participant ID; TV profile updates reach all connected phones.
- Added optional singer selection when queueing, persisted with the TV queue/current song and shown separately from requester information in phone Queue and Now Playing. Legacy entries remain readable.
- Eighty-five focused Flutter tests, 28 focused TV tests, Flutter analysis, and both key-safe debug builds passed. APKs not installed; live multi-phone verification pending.

## Unreleased — phone Queue management, 2026-11-30

- Added touch drag handles for upcoming songs, using stable TV queue-entry IDs and revisioned V2 reorder commands. The phone waits for the TV snapshot before displaying a committed order.
- Added requester ID parsing, a small YOU badge, and own-request Remove controls. The TV now rejects cross-participant removals with `not_request_owner`; entries without owner IDs remain protected.
- Updated Clear upcoming confirmation to explicit CANCEL/CLEAR QUEUE actions. Forty-nine focused Flutter tests, twelve focused TV tests, Flutter analysis, and one key-safe debug build per affected app passed. APKs not installed.

## Unreleased — TV Join right-column layout, 2026-11-30

- Aligned the right Join column to the full height of the QR/PIN panel, with consistent widths and spacing for the status card, side-by-side actions, and guide.
- Replaced the compressed horizontal guide with a vertically numbered, italic three-step card that fills available space. Six focused TV Join tests and one key-safe TV debug build passed; APK not installed.

## Unreleased — TV Stage queue motion and metadata, 2026-11-29

- Smoothed the floating queue slide to 700 ms in (ease out) and 550 ms out (ease in), with no opacity animation.
- Improved display-only title/artist formatting: prefer structured artist, strip known karaoke/video labels and exact channel suffixes, and split clear artist-first video titles. Ambiguous titles remain title-only; original TV queue data is unchanged.
- Five focused TV Stage tests and one key-safe TV debug build passed. APK not installed; live visual acceptance pending.

## Unreleased — TV Stage queue slide and spacing, 2026-11-29

- Replaced the temporary UP NEXT panel's fade with a rightward slide (550 ms in, 400 ms out). Queue updates during exit reverse the existing panel toward its visible position.
- Increased internal padding, heading and entry spacing, and title-to-artist spacing without changing the three-song projection, six-second timer, or TV-owned queue. Three focused TV presentation tests and one key-safe TV debug build passed; APK not installed.

## Unreleased — TV Stage queue overlay polish, 2026-11-29

- Lowered the floating queue panel background to 50% opacity and border to 18% without fading song text. A fixed-width label column aligns NEXT, 02, and 03 titles and artists.
- Preserved its three-song cap and six-second refresh/fade behavior. Three focused TV presentation tests and one key-safe TV debug build passed; APK not installed.

## Unreleased — TV floating queue refinement, 2026-11-29

- Kept the Stage Mode queue overlay to the first three authoritative upcoming songs. Display-only formatting removes known karaoke and provider labels, and shows a separate artist when present. Open karaoke entries without artist metadata show the conservatively cleaned title alone.
- Softened the upper-right panel to 80% navy opacity with a low-contrast border and tighter sizing. Existing six-second refresh and fade behavior remains. Three focused TV presentation tests passed; one key-safe TV debug APK built and was not installed.

## Unreleased — TV Stage Mode, 2026-11-29

- Replaced the active-playback dashboard with a fitted, large YouTube view and a temporary upper-right queue panel. The panel shows up to three TV-owned upcoming entries and fades after six seconds. Join QR/PIN, phone management, queue authority, and player integration are unchanged.
- Four focused TV JVM tests passed; one key-safe TV debug APK built. APK not installed; on-device layout, focus, picture, and sound acceptance remain open.

## Unreleased — compact mobile toast layout, 2026-11-29

- Kept Starting on TV and Queue cleared on one line, reduced toast side padding, and expanded the text block beside the existing status icon. Long queue details can use up to three lines within safe screen margins.
- Notification triggers and dismissal timing are unchanged. Sixty-two focused widget tests and Flutter analysis passed; the key-safe mobile debug APK built and was not installed.

## Unreleased — TV join right-side composition, 2026-11-29

- Redesigned the right side of the TV join screen with horizontal status details, side-by-side equal-width New Invitation and Manage Phones buttons, and a three-column informational guide. Kept the conditional owner action and all V2, QR, PIN and playback behavior.
- Six focused TV join presentation tests passed and one key-safe TV debug APK built. Not installed; on-device visual and D-pad checks remain.

## Unreleased — simplified TV Manage Phones, 2026-11-29

- Removed summary count cards, large phone icons, and heavy device-row backgrounds from Manage Phones. Kept compact phone rows with an Offline label only when needed, smaller Revoke actions, and the existing session-end confirmation plus Owner PIN authorization.
- Focus highlighting is cyan for the currently focused action; the destructive action keeps subtle red text. Six focused TV presentation tests and one key-safe TV debug build passed after the final label change. APK not installed.

## Unreleased — TV Quick Connection Guide card, 2026-11-29

- Simplified the TV join guide to one subtle bordered card with three numbered, italic instructions. Removed the prior icons, step badges, subtitle, and dividers while keeping QR, PIN, session, and playback behavior unchanged.
- Six focused TV join presentation tests passed; one key-safe TV debug APK built. APK not installed; TV visual acceptance pending.

## Unreleased — compact TV owner administration, 2026-11-29

- Removed the large Owner Controls keypad. TV owner setup, opening a shared session, and playback activation now request the existing 8–12 digit Owner PIN in a compact TV-local prompt.
- Moved End Shared Session into Manage Phones. It requires TV-local confirmation and then successful Owner PIN authorization through the existing server method. Kept the dialog footprint, revocation, shared pairing PIN, and V2 security unchanged.
- Nineteen focused TV JVM tests and one key-safe TV debug build passed. APK not installed; D-pad and Android TV keyboard behavior await device review.

## Unreleased — Manage Phones TV layout, 2026-11-28

- Kept the Manage Phones dialog footprint while adding separate connected/paired counts, compact connected/offline phone rows, scrollable device list, visible focus actions, and confirmation before revocation. Existing pairing and revocation paths are unchanged.
- Six focused TV JVM tests passed; one key-safe TV debug APK built without installation.

## Unreleased — TV Owner Review UI retirement, 2026-11-28

- Removed the TV Owner Review button, preview, review checkboxes, approval/revocation UI, and UI-only callbacks. Kept PIN-protected Owner Controls for enrollment, shared-session administration, and activation, plus New Invitation and Manage Phones.
- Preserved existing eligibility records and authority checks. Ten focused TV JVM tests passed; the key-safe TV debug APK built without installation. Fresh TV activation still needs a previously approved eligible-video record.

## Unreleased — Discover category cleanup, 2026-11-28

- Removed the small ONLINE and SONGBOOK source labels from Discover cards. Removed Worship Songs and Kids & Family from the carousel and its online-query map; the underlying Platinum Songbook remains intact.
- Updated carousel and category tests for eight categories. Thirty-five focused Flutter tests and analysis passed; the key-safe mobile debug APK built without installation.

## Unreleased — Hybrid Discover recommendations, 2026-11-28

- Raised the persisted category discovery budget from three to six search requests per UTC day, prioritized missing category caches, and cached empty screened results to avoid repeat requests. Trending's separate chart path and existing refresh windows remain.
- Added persisted per-category ONLINE/SONGBOOK alternation and retained exposure-based selection freshness. Expanded explicitly classified OPM/International Songbook pools; Trending uses only curated offline fallback with a clear description. The Discover card layout and karaoke search action are unchanged.
- Focused Discover tests and Flutter analysis passed; one key-safe mobile debug APK built without installation. Live online-provider acceptance remains pending.

## Unreleased — Fresh Discover selections, 2026-11-28

- Added an anonymous local exposure history for all ten Discover categories. Fresh launch selections and category reentry now favor unseen songs, use weighted popularity/relevance signals, and repeat only as small pools become exhausted. Cached online pools are read without extra API requests; offline Songbook picks retain their existing launch selection path.
- Thirty-four focused Flutter tests and Flutter analysis passed. One key-safe mobile debug APK built without installation; live phone display remains unverified.

## Unreleased — Dynamic Discover recommendations, 2026-11-28

- Added separate 72-hour per-category YouTube metadata pools for the nine non-Trending Discover categories, music-category and view-count search signals, strict song/artist screening, a persisted three-search daily cap, request coalescing, failure backoff, and offline Platinum fallback. Preserved Trending Now's 24-hour chart source.
- Discover rows now show music-note badges and a compact YOUTUBE/OFFLINE source label; selection still opens the existing karaoke search and never queues a source video directly. Fixed a pending-future cleanup cycle found by focused tests.
- Twenty-eight focused Flutter tests and Flutter analysis passed. One key-safe mobile debug APK built without installation. Two bounded live category-search checks returned HTTP 403, so online provider compatibility and device display remain unverified.

## Unreleased — Trending Now replaces New Songs, 2026-11-28

- Made Trending Now the first of ten Discover categories, with the same card and song rows as the nine offline categories. Removed NEW/release-date/updated labels; suggestion badges are local list positions, not Platinum numbers or claimed chart ranks.
- Switched dynamic recommendations from MusicBrainz releases to the official YouTube Philippines music `mostPopular` chart, with conservative title/channel screening and a separate 24-hour SQLite cache that expires within 30 days. Suggestions still launch the existing karaoke search and never directly queue chart videos. The previous New Songs entry below is historical.
- Twenty-four focused Flutter tests and analysis passed; one bounded live chart request returned 30 music-category videos; the key-safe mobile debug APK built. It was not installed, and live phone display remains unverified.

## Unreleased — New Songs Discover category, 2026-11-28

- Added a separate, cached MusicBrainz recent-recording source as the tenth Discover category. Five recent metadata entries rotate when revisited; NEW badges and release dates replace invented Platinum numbers. Selection uses the existing karaoke search and does not queue automatically.
- Added a 24-hour SQLite cache, bounded 100-song pool, conservative date/reissue screening, and a fail-closed public contact configuration in the existing key-safe mobile build script. Twenty-four focused tests and Flutter analysis passed. One bounded live MusicBrainz request confirmed the expected metadata fields; the key-safe mobile debug APK was rebuilt with the owner-supplied contact. No APK was installed; live in-app display remains unverified.

## Unreleased — Mobile Remote connection status, 2026-11-28

- Replaced duplicate offline and raw exception text in Remote with one compact, theme-aware connection card. Network timeouts and security failures receive distinct safe messages; reconnecting shows a reduced-motion-aware progress indicator. The card opens the existing Connection modal without duplicate routes.
- Hid cached Remote song, progress, and queue count until an authenticated authoritative snapshot arrives. A successful snapshot clears obsolete connection errors. Existing V2 authentication, TV authority, and command validation remain unchanged.
- Sixty-five focused Flutter tests, Flutter analysis, and the key-safe mobile debug build passed. The APK was not installed; live reconnect review is pending.

## Unreleased — Premium TV Join Shared Session UI, 2026-11-27

- Refined the Android TV join screen with official branding, a larger live QR and cyan PIN, aggregate authenticated-phone count, anonymous revocation controls, compact session footer, and focused D-pad actions. Existing V2 pairing and playback logic remain unchanged.
- Changed QR bitmap rendering to one bulk pixel write after an initial emulator startup ANR. Five focused TV JVM tests and the final key-safe TV debug build passed. The APK was installed with `-r` on the TV emulator; its 1920×1080 join screen, live QR/PIN, aggregate count, and focused action were visually checked. Scanning, other remote actions, smaller TV layout, and physical hardware remain pending.

## Unreleased — Arctic White and Deep Cobalt mobile Light Mode, 2026-11-26

- Replaced the centralized Light Mode palette with Arctic White backgrounds, white cards, navy text, cobalt actions, and coordinated blue-gray secondary surfaces. Aligned Home pressed cards, Remote secondary icons, Material bottom sheets, loading indicators, and disabled buttons; preserved Dark Mode tokens, the official logo, and the red Remote Stop treatment.
- Forty-six focused Flutter tests and Flutter analysis passed. The key-safe mobile debug APK built at `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`; it was not installed. Live visual review remains pending.


## Unreleased - Compact toast and red Remote Stop, 2026-11-26

- Centered global floating notice content and combined queue-add title/position into one naturally wrapping supporting line. Styled only the Remote Stop action with distinct dark/light red default, pressed, and disabled states; its existing command remained intact. Fifty-eight focused Flutter widget tests and analysis passed. Key-safe mobile debug APK built; no TV build or installation was performed.

## Unreleased - V2 connection reliability, 2026-11-26

- Added an automatically restored emulator WSS bridge, active-LAN TV QR addressing and pinned same-TV/session rediscovery after a physical TV IP change. Controlled bridge removal recovered within eight seconds; 25 focused Flutter tests, a TV joining test, Flutter analysis and both key-safe builds passed. APKs installed with data preserved; physical hardware remains unverified. See [the report](docs/104-V2-CONNECTION-RELIABILITY.md).

## Unreleased - Songbook category chip selection, 2026-11-26

- Made the entire active All/OPM/International chip visibly blue in both themes, with contrasting text and border. Kept inactive chips subdued, made the full 48 px chip respond to touch, and retained category filtering. Fourteen focused Songbook/modal tests and Flutter analysis passed. Built the key-safe mobile APK, installed it on emulator-5556 with adb install -r, visually verified all three selected surfaces, and received user confirmation.

## Unreleased - Content-hugging mobile toasts, 2026-11-26

- Sized the shared floating notification from its actual text, icon, spacing, and padding, capped to the screen width with 16 px side margins. Kept the existing motion and dismissal timing, used semantic green/blue/amber/red icons, and allowed long queue titles to wrap. Forty-five focused tests and Flutter analysis passed; key-safe mobile APK built without installation.

## Unreleased - Automatic first-song playback, 2026-11-26

- The TV now promotes the first eligible queued song when an authenticated V2 add succeeds in an idle session, using the existing durable queue-to-current handoff and IFrame driver. Later adds remain upcoming. Phone feedback waits for authoritative PLAYING before confirming playback. Twenty-nine focused TV tests, 69 focused Flutter tests, Flutter analysis, and both key-safe debug builds passed. APKs not installed; live video/audio acceptance pending. See [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/103-AUTOMATIC-FIRST-SONG-PLAYBACK.md).

## Unreleased - Global mobile UI integration audit, 2026-11-26

- Paused Discover carousel rotation while a full-screen Home modal or floating Search covers it, resuming when Home returns. Preserved theme, motion, search, V2, and queue behavior. Ninety-two affected tests and Flutter analysis passed. Key-safe mobile APK built, installed and relaunched on phone emulator-5556; TV unchanged. Dark/Light and Queue/Connection screenshots are in [the audit report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/102-GLOBAL-MOBILE-UI-INTEGRATION-AUDIT.md).

## Unreleased â€” Global mobile color system, 2026-11-26

- Replaced gold UI accents with centralized Soft Midnight Navy and Ice Blue palettes across mobile screens, dialogs, sheets, and notices. Added stronger blue Light Mode selection and contrast-checked error text while retaining green success and red error semantics. Preserved the official logo and theme preference. Focused Flutter tests, analysis, and the key-safe mobile debug build passed; APK not installed. See [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/101-GLOBAL-SOFT-MIDNIGHT-AND-ICE-BLUE.md).

## Unreleased â€” Premium mobile TV Remote, 2026-11-26

- Refined the Remote header, Now Playing card, progress, and playback controls around an 84 px Play/Pause centerpiece. Put -10 sec, Stop, and +10 sec in one balanced row; retained Open Queue with a live count. Removed the Remote Clear upcoming shortcut while keeping Queue's confirmation and TV command unchanged. Seventeen focused tests, Flutter analysis, and the key-safe mobile build passed. Installed and visually reviewed the new Remote on phone emulator `emulator-5556`; live playback was not retested. See [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/100-PREMIUM-TV-REMOTE-REDESIGN.md).

## Unreleased â€” Queue header alignment, 2026-11-26

- Made the UP NEXT header explicitly full width so Clear all reaches the same right content edge as upcoming cards. Added geometry assertions at six phone widths; existing clear confirmation and current playback preservation remain covered. Sixteen focused tests, Flutter analysis, and the key-safe mobile debug build passed. APK not installed.

## Unreleased â€” Songbook chevron tile, 2026-11-26

- Replaced the first-letter filter's plain chevron with a 38 px rounded tile and theme-aware colors. Added subtle field press feedback and chevron rotation during the existing alphabet sheet, with one tap handler and a duplicate-open guard. Seven focused widget tests, Flutter analysis, and the key-safe mobile debug build passed. APK not installed.

## Unreleased â€” Songbook alphabet sheet, 2026-11-26

- Replaced the tall letter dropdown with a compact Aâ€“Z bottom sheet. Kept the existing closed filter, songbook query behavior, and Dark/Light theme integration. Five focused widget tests, Flutter analysis, and the key-safe mobile debug build passed. Installed and relaunched on phone emulator `emulator-5556` without clearing data; visually checked the sheet and Z results. See [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/99-SONGBOOK-ALPHABET-SHEET.md).

## Unreleased â€” Mobile brand typography and rounded icons, 2026-11-26

- Bundled Inter and Sora with their OFL notices. Applied Inter through the centralized mobile theme and shared text styles, and Sora Bold to the K-OKE wordmark. Reused the official logo's transparent generated cutout for the 42 px Home lockup. Standardized mobile icons on Flutter's rounded Material variants and assigned recognizable book, remote, queue, and connected-TV Home icons without changing actions. Updated the branding generator to refresh the header derivative from the unchanged master artwork. Sixty-two affected widget tests, Flutter analysis, the key-safe mobile debug build, and branding-generator syntax validation passed. The final APK was installed on the phone emulator without clearing data; Dark and Light Home screenshots were reviewed. See [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/98-MOBILE-BRAND-TYPOGRAPHY-ICONS.md).

## Unreleased â€” Global mobile Dark and Light Mode, 2026-11-26

- Added centralized semantic color tokens and a persisted theme choice, with Dark Mode as the default. The Home header toggle updates Home, Songbook, floating Search, Discover, Queue, Remote, Connection, notices and dialogs without changing V2 behavior. A Search overlay correction removed an inherited square input fill in Light Mode. Fifty focused Flutter tests, analysis, and the final key-safe mobile debug build passed. An earlier build was installed on the phone emulator without clearing data for visual review and a preference persistence check; the final build has not been installed. See [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/97-GLOBAL-MOBILE-THEMES.md).

## Unreleased â€” Compact mobile Queue screen, 2026-11-25

- Removed the redundant header count; added a subtle UP NEXT count badge and compact Clear all action with confirmation and success/error notices. Tightened Now Playing and queue-entry spacing, preserved 48 px queue controls and unique occurrence IDs, and added a quiet empty state. Sixteen focused Queue/Remote widget tests, Flutter analysis, and the key-safe mobile debug build passed; APK not installed.

## Unreleased â€” Mobile responsive audit, 2026-11-25

- Let Home shortcut cards grow with system text scaling and constrained the search-result Add action to prevent narrow-screen overflow. Added targeted width, height, text-scale, keyboard, dialog, long-list, and landscape widget coverage. Sixty-two focused tests, Flutter analysis, and the key-safe mobile build passed; the updated APK was installed on the phone emulator without clearing data for limited visual review. See [the audit](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/96-MOBILE-RESPONSIVE-AUDIT.md).

## Unreleased â€” Compact floating mobile notices, 2026-11-25

- Centered the shared notice surface at up to 340 px with compact padding, icons, and rounded corners; retained the navy/cyan/gold/red palette and SnackBar placement above system UI. Shortened queue, search, and connection copy, including a separate â€œAdded another copyâ€ confirmation when the video is already upcoming. Added tone-specific durations and a gentle fade alongside the existing slide. Twenty-two focused widget tests and Flutter analysis passed; the key-safe mobile debug APK built but was not installed.

## Unreleased â€” Mobile notification palette, 2026-11-25

- Unified floating notifications on a dark navy surface with a neutral blue-gray border and subtle shadow. Success and information icons use cyan, warnings use gold, and errors use red. Queue confirmations now use a cyan check, white title, muted song text, and cyan upcoming count. Inline Search, Connection, and Remote alerts use the same severity colors. Existing triggers, timing, placement, search, queue, and connection behavior are unchanged. Thirty-two focused widget tests, Flutter analysis, and the key-safe mobile debug build passed; APK not installed.

## Unreleased â€” Discover Songs automatic rotation, 2026-11-25

- Restored five-second automatic category rotation with horizontal sliding, continuous wraparound, manual-swipe and dot-tap timer reset, foreground lifecycle handling, and reduced-motion support. Fourteen focused widget tests, Flutter analysis, and the key-safe mobile debug build passed; APK not installed. Cleared a pre-existing missing-braces Songbook lint with no behavior change. See [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/95-DISCOVER-AUTOMATIC-CAROUSEL.md).

## Unreleased â€” Global mobile performance optimization, 2026-11-25

- Avoided loading the complete Songbook JSON on verified warm opens; switched Songbook and Queue to lazy sliver rendering while retaining entry IDs and existing actions. Local widget/host measurements show less initial work; final analysis, regression tests, profile timing and APK build remain blocked by automatic approval review usage limits. See [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/94-GLOBAL-MOBILE-PERFORMANCE.md).

## Unreleased â€” Global mobile motion system, 2026-11-25

- Added shared animation timing, reduced-motion handling, navigation transitions, touch feedback, content-state transitions and consistent transient notices across the phone UI. Queue insertion, removal and reorder animate by unique queue-entry ID, preserving duplicate-song independence and TV authority. Flutter analysis, 41 focused widget tests and the key-safe mobile build passed; APK not installed. See [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/93-GLOBAL-MOBILE-MOTION-SYSTEM.md).

## Unreleased â€” Discover sliding carousel and five picks, 2026-11-25

- Added visible horizontal category slide transitions, removed automatic rotation, and condensed pagination to a moving five-indicator window. Increased selections to five real source-index songs per existing curated category while retaining the shared Songbook row and karaoke search action. Ten focused tests, Flutter analysis and the key-safe mobile build passed; APK not installed.

## Unreleased â€” Premium Home navigation cards, 2026-11-25

- Replaced the four stacked-icon Home shortcuts with compact horizontal icon-and-text cards. Equalized their default styling and removed Remoteâ€™s permanent cyan highlight while keeping all navigation actions. Twelve focused widget tests, Flutter analysis and the key-safe mobile build passed; APK not installed.

## Unreleased â€” Discover carousel and Connection refinement, 2026-11-25

- Restored swipeable Discover category navigation with compact pagination dots and content-sized cards. Kept the shared Songbook row. Removed the manual Reconnect TV button from Connection while retaining automatic retry and existing V2 actions. Fifteen focused widget tests, Flutter analysis and the key-safe mobile build passed; APK not installed.

## Unreleased â€” Discover Songs and Songbook UI unification, 2026-11-24

- Reused the Songbook row in Discover Songs for identical number badges, text, search buttons and dividers. Replaced discovery dots with scrollable category chips backed by the existing curated pools. Focused widget tests and Flutter analysis passed; the mobile APK was built but not installed.

## Unreleased â€” Home search dismissal reset, 2026-11-24

- Closing floating search with X or Back clears the query and restores the Home placeholder. Pending search responses are invalidated; active search and queue actions are unchanged. Six focused widget tests, Flutter analysis and the key-safe mobile debug build passed; APK not installed.

## Unreleased â€” Android icon mask and TV banner refinement, 2026-11-24

- Removed the supplied PNG's connected black outer background only in generated Android icon and banner derivatives. Rescaled the mobile/TV legacy and adaptive foregrounds within launcher safe areas, and regenerated the navy TV banner without the black tile. The original master and app behavior are unchanged. Both key-safe debug builds and packaged resource checks passed; installed launcher appearance remains unverified. See [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/88-ICON-MASK-AND-TV-BANNER-REFINEMENT.md).

## Unreleased â€” Official K-OKE Android branding, 2026-11-24

- Added the supplied logo as the mobile Home asset and replaced the phone and TV launcher icons with generated legacy/adaptive resources. Replaced the TV's gradient-only Leanback banner with a navy banner containing the unmodified logo and K-OKE wordmark. The Home header no longer shows join status. Four focused Flutter tests, analysis, both key-safe debug builds, and APK resource-reference checks passed; APKs not installed. See [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/87-OFFICIAL-BRANDING-INTEGRATION.md).

## Unreleased â€” Premium mobile typography and spacing, 2026-11-24

- Added reusable phone typography and four-point spacing tokens. Refined Home card, search result, Discover Songs, and Songbook text hierarchy, row alignment, compact gaps, and long-text ellipsis without changing navigation, search, queue, pairing, or TV behavior. Focused widget tests, Flutter analysis, and the key-safe mobile debug build passed; APK not installed.

## Unreleased â€” Queue confirmation and repeated songs, 2026-11-24

- Allowed repeated YouTube video IDs in the TV-owned session queue while retaining unique queue-entry IDs, authenticated commands, revisions, and current/upcoming persistence. Added a floating phone notification after accepted Add to queue and a distinct error notification after rejection. See [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/86-QUEUE-CONFIRMATION-AND-REPEATS.md).

## Unreleased â€” Premium Connection tutorial refinement, 2026-11-24

- Replaced the Connection card's cartoon illustration with a lightweight TV and camera-phone vector scene, abstract non-scannable QR motif, restrained one-pass scan animation and connected checkmark. Kept the same captions and Connection actions. Seven focused widget tests, Flutter analysis and the key-safe mobile debug build passed; APK not installed.

## Unreleased â€” Connection QR tutorial UI, 2026-11-24

- Replaced technical Connection-card details with a reusable, responsive QR-and-K-OKE-phone illustration and a connection-aware caption. Kept the header status indicator and existing Scan QR, debug paste, reconnect and unpair actions. Six focused widget tests, Flutter analysis and the key-safe mobile debug build passed; APK not installed.

## Unreleased â€” Phase 10.8 code-join security review, 2026-11-24

- Traced QR invitation, session PIN, NSD discovery, certificate pinning and V2 join guards. Independent six-digit-code joining is blocked because NSD cannot authenticate the TV certificate, and the existing PIN is not invitation-scoped. Documented the required authenticated bootstrap in [the review](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/85-DUAL-TV-CONNECTION-SECURITY-REVIEW.md). No application behavior or APK changed. Baseline 81 Flutter tests and analysis passed; TV JVM task passed as up-to-date.

## Unreleased â€” Phase 10.7 premium Songbook list, 2026-11-24

- Replaced plain numbered Songbook result rows with rounded gold-number badges, flexible title/artist text, subtle separators and circular elevated cyan search buttons. Preserved the same catalog entries, filters, source references, pagination and karaoke search callback. Four focused widget tests, all 81 Flutter tests, analysis and the key-safe mobile debug build passed; APK not installed. See [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/84-PREMIUM-MINIMALIST-SONGBOOK-LIST.md).

## Unreleased â€” Phase 10.6 complete discovery categories, 2026-11-24

- Filled Love Songs, Duets, 80s & 90s Classics, Pop & Rock, Christmas Favorites, Worship Songs, and Kids & Family with reviewed real Platinum catalog IDs and documented category/recognition evidence. Added schema 13 anonymous exposure history and one-per-launch weighted random selection: four songs per category, 75% popular/curated, no duplicate catalog ID within a launch. Existing carousel, song search and V2 queue remain unchanged. Five focused tests, all 81 Flutter tests, analysis and the key-safe mobile debug build passed; APK not installed. See [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/83-COMPLETE-DISCOVERY-CATEGORIES.md).

## Unreleased â€” Phase 10.5 Song Discovery, 2026-11-24

- Added a nine-category Home discovery carousel with nine-second rotation, swipe, pause/resume behavior and real offline Songbook metadata picks. OPM and International have reviewed source-ID pick lists; seven categories remain visibly pending classification. Suggested-song selection reuses karaoke search and never queues automatically. Added schema 12 anonymous local selection/accepted-add counters for deterministic on-device ranking. Four focused discovery tests, the full Flutter suite, analysis and key-safe mobile build passed; APK not installed. See [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/82-SMART-SONG-DISCOVERY.md).

## Unreleased â€” Phase 10.4 floating karaoke search, 2026-11-24

- Replaced the expanded Home search section with one compact bar and moved real results, loading/errors and Add to queue into a focused overlay above a blurred Home screen. Search icon and keyboard Search reuse the existing handler; duplicate in-flight submissions are suppressed. Seven focused widget tests, all 76 Flutter tests, analysis and the key-safe mobile debug build passed. APK not installed. See [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/81-FLOATING-KARAOKE-SEARCH.md).

## Unreleased â€” Home search and Connection modal, 2026-11-24

- Moved karaoke search and results to the top of Home, replaced the Search shortcut with Connection, and moved the existing V2 join controls into a full-screen modal. Songbook, Remote, Queue, pairing and TV-authoritative commands keep their existing handlers. Six focused widget tests, all 72 Flutter tests, analysis and the key-safe mobile debug build passed. APK not installed. See [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/80-HOME-SEARCH-AND-CONNECTION-MODAL.md).

## Unreleased â€” Phase 10.2 premium phone remote UI, 2026-11-24

- Replaced the persistent phone queue/remote dashboard with Home shortcuts and separate full-screen Remote and Queue views. Added large V2 playback controls, actual current-song details and progress, connected/idle/error states, preserved queue Remove/Reorder and confirmed Clear Upcoming. The same authenticated TV-authoritative V2 session remains in control; Songbook and karaoke search are unchanged. Nine focused widget tests, all 68 Flutter tests, analysis and the key-safe mobile debug build passed. APK not installed. See [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/79-PREMIUM-PHONE-REMOTE-UI.md).

## Unreleased â€” Phase 10.1.1 TV join correction, 2026-11-23

- Diagnosed the absent QR: two TV activities in one task caused the foreground WSS listener to fail binding, while the saved PIN remained visible; the running APK also differed from the Phase 10.1 build. Made the launcher activity single-task, added a decodable live-QR regression test and clear QR-unavailable state, removed legacy join text, and compacted phone/footer presentation. Seventy TV JVM tests and the key-safe TV debug build passed. APK not installed; live UI and QR scanning remain pending. See [the updated report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/78-MINIMALIST-TV-JOIN-SHARED-SESSION.md).

## Unreleased â€” Phase 10.1 minimalist TV join screen, 2026-11-23

- Replaced the idle TV home presentation with a dark-navy 16:9 V2 join screen showing the actual QR/PIN/countdown, authenticated connected phones, owner and phone-management actions, and TV-owned playback/queue footer. Kept existing V2 authentication, invitation rotation, owner PIN, and YouTube player behavior. See [the implementation report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/78-MINIMALIST-TV-JOIN-SHARED-SESSION.md). No APK installed.

## Unreleased â€” Songbook reference-image UI, 2026-11-23

- Refined the phone Songbook modal to follow the supplied dark-navy reference: compact heading, three equal All/OPM/International buttons, full-width local search, a single Aâ€“Z dropdown, divider and aligned numbered song rows. Kept the complete catalog in All, combined filters, pagination, per-song YouTube search and modal close/Back behavior. Four focused widget tests, all 61 Flutter tests, analysis and the key-safe phone debug build passed. No TV or V2 changes; APK not installed. See [the UI report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/77-SONGBOOK-REFERENCE-UI.md).

## Unreleased â€” Phase 9.1 complete PDF songbook import, 2026-11-23

- Re-extracted all 78 pages of the owner-supplied Platinum Volume 59 PDF; imported 7,646 numbered references as 7,637 distinct songs after nine title-and-artist consolidations. Added phone SQLite schema 11, complete metadata asset, source-number search and visible All/OPM/International/Visayan/Ilocano/Needs review categories. Preserved the Songbook modal, direct search, V2 queue/playback and historical records. All 60 Flutter tests, analysis and the key-safe debug build passed; see [the report](docs/76-COMPLETE-PLATINUM-SONGBOOK-IMPORT.md). No APK installed.

## Unreleased â€” Songbook modal UI, 2026-11-23

- Replaced the expanded phone Songbook with one main-screen button and a full-screen scrollable modal. Kept offline browsing, filtering, numbered rows and song-to-karaoke search. Added X/Back and 390 px scrolling widget tests; constrained pagination text to avoid phone-width overflow. All 59 Flutter tests, analysis and the key-safe mobile debug build passed. APK not installed.

## Unreleased â€” V2 invitation lifetime, 2026-11-23

- Extended the owner-opened TV shared-session QR from two minutes to exactly ten minutes (600,000 ms). The TV expiry and label now use one constant; the phone rejects a QR that expires after scanning but before Join. Added deterministic TV/Flutter boundary and rotation tests. Session lifetime, PIN, certificate pinning, authentication, and V2 authority are unchanged. Both key-safe debug APKs built; neither was installed.

## Unreleased â€” Phase 9 offline digital songbook, 2026-11-23

- Extracted all 78 pages of the supplied Platinum Volume 59 index into a metadata-only asset; recorded 7,646 numbered rows, source pages, source-number collisions and conservative category/exclusion status. Added SQLite migration 10, an offline indexed/paged repository and a phone Songbook section feeding the existing karaoke YouTube search and V2 queue. Direct search, TV player, owner controls and V2 authentication remain intact. See [Phase 9 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/74-PHASE-9-DIGITAL-SONGBOOK.md) and [ADR-026](docs/adr/ADR-026-offline-songbook-metadata.md).

## Unreleased â€” Phase 8J.15 owner activation synchronization, 2026-11-23

- Fixed the missing TV-to-phone authority update after PIN-protected V2 activation. The TV now sends an ordered `SESSION_UPDATE` to authenticated participants; phones validate the mode and event sequence, update their cached authority and refresh their controls. Existing TV snapshots still restore authority after reconnect. Sixty-four TV tests, 21 focused Flutter tests, Flutter analysis and both key-safe debug builds passed. APKs were not installed; two-phone live acceptance remains pending. See [report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/71-V2-OWNER-ACTIVATION-SYNCHRONIZATION.md).

## Unreleased â€” Phase 8J.14 V2-only consolidation, 2026-11-23

- Replaced normal phone V1 screens with one V2 search, shared queue and remote; retired V1 phone transport, queue-controller source and unused iOS V1 Keychain channel while retaining saved data. The TV now starts pinned WSS only, displays V2 QR/PIN and queue, and exposes PIN-protected owner activation, review and participant management. Kept strict TV API and independent eligibility prerequisites. Sixty-three TV tests, 30 focused Flutter tests, analysis and both key-safe Android debug builds passed; live and iOS limits are in [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/70-V2-ONLY-ARCHITECTURE-AND-V1-RETIREMENT.md). No APK was installed.

## Unreleased â€” Phase 8J.13.1 playback revision hotfix, 2026-11-23

- Fixed queue-only edits resetting the durable TV playback record, revision and command history, which caused live `PLAY` requests from both phones to fail the storage revision check. Extended debug-only correlation fields and added focused restart, queue-add and Next/ENDED tests. Twenty-seven TV tests, 16 Flutter tests, Flutter analysis and both key-safe debug builds passed. Installed the updated APKs without clearing data. Zombie, NARDA and BUKO advanced on actual IFrame `ENDED` events; video frames were observed and the owner confirmed audible backing for each. Both phones synchronized and the TV returned to idle. Post-completion Add and Play passed with phone, TV memory and TV storage all at playback revision 33 before the command. Seek commands occurred during playback, so the run was not uninterrupted full length. See [report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/69-PLAYBACK-REVISION-SYNCHRONIZATION-HOTFIX.md).

## Unreleased â€” Phase 8J.13 continuous karaoke queue, 2026-11-23

- Unified TV-owned natural completion and manual Next through the durable queue handoff; added fresh Replay identity, idle on empty queue, and bounded skip only for explicit permanent video errors. Kept authenticated V2 authority and V1 unchanged. Twenty focused TV tests, 44 focused Flutter tests, Flutter analysis and both key-safe debug builds passed. No APK installation or live audio/video claim. See [Phase 8J.13 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/68-CONTINUOUS-KARAOKE-QUEUE.md).

## Unreleased â€” Phase 8J.12 open karaoke playback, 2026-11-23

- Superseded mandatory reviewer approval for V2 search-result queueing with authenticated karaoke-metadata screening; retained TV queue authority, atomic handoff, review history, revocation and revision checks. Updated phone shared-search message and queue payload. TV JVM suite (57), Flutter analysis, 16 focused phone tests, and both key-safe debug builds passed. No live playback claim. See [Phase 8J.12 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/67-OPEN-KARAOKE-PLAYBACK-AND-HANDOFF.md).

## Unreleased â€” Phase 8J.6 YouTube error-state recovery, 2026-11-23

- Explicit V2 PLAY from a retained `error` state now commits `loading` and reloads the same approved video through the existing IFrame driver. Revision, eligibility, idempotency, and queue safeguards remain. TV JVM suite (55), focused phone tests (15), Flutter analysis, and both key-safe debug builds passed; no APK installed or live audio/video claim. See [Phase 8J.6 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/66-YOUTUBE-ERROR-STATE-PLAY-RECOVERY.md).

## Unreleased â€” Phase 8J.5 PLAY error-state investigation, 2026-11-23

- Confirmed that the reported PLAY matched the TV revision but was rejected because the retained current video had timed out into `error`. Renamed later non-revision diagnostic rejections to `command_validation`; playback behavior is unchanged. The recovery design remains a proposal. See [Phase 8J.5 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/65-INVALID-PLAYBACK-STATE-INVESTIGATION.md).

## Unreleased â€” Phase 8J.4 V2 revision diagnostics, 2026-11-23

- Added debug-only, credential-free `KOKE_V2_DIAG` events at phone command/snapshot handling and TV revision validation/snapshot publishing. No playback behavior changed. Flutter analysis, 15 focused Flutter tests, 18 focused TV tests, and key-safe debug builds passed. APKs were not installed; live cause remains unverified. See [Phase 8J.4 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/64-V2-PLAYBACK-REVISION-DIAGNOSTICS.md).

## Unreleased â€” Phase 8J.3 V2 playback revision ordering, 2026-11-22

- Correlated phone snapshot replies with pending requests and ordered TV snapshots and broadcasts by server event sequence. Reconnect still accepts a lower authoritative TV revision; stale commands remain rejected. Focused Flutter and TV tests, Flutter analysis, and key-safe mobile debug build passed. Live two-phone verification remains open. See [Phase 8J.3 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/63-V2-PLAYBACK-REVISION-RECONNECTION.md).

## Unreleased â€” Phase 8J TV restart and V2 revision recovery, 2026-11-22

- Diagnosed a restored TV queue at revision 7 with idle playback revision 0; the TV's `UP NEXT` count read V1 state, while the phone could retain an older higher V2 playback revision across reconnect. The phone now replaces its cache from a complete authoritative TV snapshot and resets it before reauthentication; the TV label reads its V2 queue when the debug gate is active. Flutter analysis, 13 focused Flutter tests, 5 focused TV tests and one key-safe flagged TV debug build passed. No updated APK install or live post-fix playback claim. See [Phase 8J report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/62-TV-RESTART-RECOVERY-AND-PLAYBACK-REVISION.md).

## Unreleased â€” Phase 8I.5 controlled V2 development gate, 2026-11-22

- Added an explicit debug-only TV build flag for V2 shared queue/playback tests, gated by TLS identity, owner enrollment, TV eligibility and API configuration. The flagged build isolates V1 playback mutations; release builds and normal debug builds remain read-only for V2. Eight focused tests and one key-safe TV debug build passed. No APK was installed or live V2 playback claimed. See [Phase 8I.5 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/61-CONTROLLED-V2-SHARED-WRITE-ACTIVATION.md).

## Unreleased â€” Phase 8I.4 Flutter V2 integration, 2026-11-22

- Added a separate phone V2 command/ack path and authoritative TV snapshot cache for shared queue and playback controls. Search candidates can be submitted by ID, but only the TV can approve eligibility. The shared controls remain disabled while the TV reports read-only mode; V1 handlers and data are unchanged. Flutter analysis, 11 focused tests and one key-safe mobile debug build passed. No APK install, TV rebuild or live V2 mutation test. See [Phase 8I.4 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/60-PHONE-V2-INTEGRATION.md).

## Unreleased â€” Phase 8I.3 TV YouTube player bridge, 2026-11-22

- Wired the gated V2 playback state machine to the existing TV IFrame player, added cue-without-autoplay recovery, and routed measured player state, errors and natural completion to V2. V1 remains authoritative; no production V2 writes or cutover were enabled. Final verification after the Replay edit passed 19 focused JVM tests and the key-safe TV debug build. No APK install or live V2 picture/audio check. See [Phase 8I.3 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/59-REAL-YOUTUBE-PLAYER-INTEGRATION.md).

## Unreleased â€” Phase 8I.2 durable TV handoff, 2026-11-22

- Stored V2 current playback and upcoming queue in one session-scoped atomic snapshot; added command-history persistence, schema 1 migration, interrupted restart recovery, and duplicate completion protection. Final 21 focused TV JVM tests and TV debug build passed. No APK install, player bridge, phone change, or production cutover. See [Phase 8I.2 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/58-DURABLE-QUEUE-TO-CURRENT-HANDOFF.md).

## Unreleased â€” Phase 8I.1 integration gate, 2026-11-22

- Confirmed one TV-owned approval and one phone's pinned-WSS V2 reconnection. Documented the unsafe dequeue/current-song recovery gap, no-op V2 player driver, read-only phone V2 client, and missing owner cutover action in [the Phase 8I.1 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/57-LIVE-V2-SHARED-PLAYBACK-INTEGRATION.md). Production V2 writes and cutover remain disabled. No application source, APK, or app data changed.

## Unreleased â€” Phase 8I gated authority migration, 2026-11-21

- Added a TV-private one-way V1/V2 authority latch, V1 and V2 mutation guards, and session-scoped TV queue files. V1 remains active; production V2 writes and cutover remain disabled because the TV key, TV-approved content and live V2 player/phone routing are missing.
- Added [ADR-023](docs/adr/ADR-023-one-way-v1-v2-authority-latch.md) and the [Phase 8I report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/56-V1-TO-V2-AUTHORITY-MIGRATION.md). Seventeen focused TV JVM tests and TV debug build passed; no mobile build or APK install.

## Unreleased â€” Phase 8H.2 shared session PIN joining, 2026-11-21

- Added TV-owner-opened V2 session lifecycle, one shared six-digit join PIN, persistent encrypted verifier/lockout/member state, individual session credentials, and owner-ended revocation. QR-pinned WSS remains mandatory; manual PIN-only first join stays paused.
- Added phone PIN entry after secure QR scan/paste and handling for `SESSION_ENDED`; fixed a PIN-dialog controller disposal assertion found during live testing. V1, TV review authority, TV eligibility registry and closed V2 mutation gates remain intact. Focused TV/Flutter tests and both debug builds passed. One phone joined by exact QR + PIN on pinned WSS and resumed after phone/TV app restarts; one TV and two phone APK installs preserved data. See [Phase 8H.2 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/55-SHARED-SESSION-PIN-JOINING.md) and [ADR-022](docs/adr/ADR-022-owner-opened-shared-pin-session.md).

## Unreleased â€” Phase 8H.1 TV owner PIN and TV API key setup, 2026-11-21

- Added TV-local D-pad PIN enrollment and review actions, encrypted salted verifier, persisted attempt limits/lockouts, and PIN-gated approval/revocation through the existing TV registry. No V1/V2 protocol or production shared-write gate changed.
- Added a key-safe TV build helper and documented the debug signing SHA-1 verified from the built APK; release SHA-1 remains unknown. [Phase 8H.1 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/54-TV-OWNER-ENROLLMENT-AND-API-KEY-SETUP.md) and [ADR-021](docs/adr/ADR-021-tv-local-owner-pin-review.md) record the design. Thirteen focused JVM tests and the TV debug build passed. One data-preserving TV emulator install let the owner enroll a private PIN; enrolled review controls survived TV-app restart. Live YouTube API verification remains open.

## Unreleased â€” Phase 8H TV availability and reviewer gate, 2026-11-21

- Added independent TV `videos.list` screening, Android application identity headers, 30-minute persisted refresh, and keyless fail-closed behavior. A TV-restricted build key is optional through `YOUTUBE_TV_API_KEY`; no key is committed or logged.
- Trusted reviewer enrollment remains blocked on the emulator because it exposes no secure local owner-auth mechanism; approval/revocation and production V2 shared writes stay disabled. See [Phase 8H report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/53-TRUSTED-REVIEWER-AND-YOUTUBE-VERIFICATION.md). Focused TV JVM tests and TV debug build passed; no mobile code or APK installation changed.

## Unreleased â€” Phase 8G TV karaoke eligibility foundation, 2026-11-21

- Added a TV-private Keystore-protected review registry with approval/revocation history, atomic persistence, and rechecks for V2 queue insertion and playback start/reconciliation. Production reviewer/checker capability and V2 shared writes remain closed; V1 and phone SQLite records are unchanged.
- Added [ADR-020](docs/adr/ADR-020-tv-owned-karaoke-review-registry.md) and the [Phase 8G report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/52-TV-OWNED-KARAOKE-ELIGIBILITY.md). Twenty-one focused TV JVM tests and the TV debug build passed; no emulator installation or mobile build was run.

## Unreleased â€” Phase 8F.1 emulator V2 QR join, 2026-11-21

- Decoded a fresh TV QR and joined one phone emulator through the existing pinned WSS flow. Both apps displayed one V2 participant. The prior reconstructed QR was invalid or expired; its exact defect was not recoverable. No application source or APK changed. Five focused Flutter tests passed. See the [Phase 8F.1 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/51-V2-EMULATOR-QR-JOIN-FIX.md).

## Unreleased â€” Phase 8F secure V2 transport, 2026-11-21

- Added a separate WSS listener for V2, persistent Keystore EC TV identity, certificate pin in QR, strict phone pin validation on join/reconnect, and plaintext V2 rejection on the V1 listener. Manual code joining is paused; production V2 queue/playback writes remain closed.
- Added [ADR-019](docs/adr/ADR-019-pinned-local-v2-tls.md) and the [Phase 8F report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/50-SECURE-V2-WEBSOCKET-TRANSPORT.md). Targeted tests and both debug builds passed. A live local QR-pinned WSS handshake, mismatch rejection, TV process restart identity and plaintext V2 rejection passed; live phone-app QR joining and physical TV were not tested.

## Unreleased â€” Phase 8E shared-control foundation, 2026-11-21

- Added a test-gated TV V2 playback state machine with explicit Play/Pause, signed relative Seek, Replay, Next and Stop, playback revisions, target-ID checks, dedupe, broadcasts and reconnect snapshots. The phone displays read-only V2 playback state. Production shared controls remain closed; V1 and the official IFrame player were not changed.
- Added [ADR-018](docs/adr/ADR-018-test-gated-v2-playback-revisions.md) and the [Phase 8E report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/49-MULTI-DEVICE-SHARED-REMOTE-CONTROLS.md). Seventeen TV JVM tests, the TV debug build, Flutter analysis, four focused Flutter tests and the key-safe mobile debug build passed. Live V2 playback/audio and physical multi-phone behavior were not tested.

## Unreleased â€” Phase 8D TV shared-queue foundation, 2026-11-21

- Added a TV-owned metadata queue snapshot with atomic persistence, serialized revisioned add/remove/reorder/clear, replay state, and read-only V2 snapshot projection. Test-gated socket mutations broadcast `QUEUE_UPDATED`; production queue writes remain closed because V2 transport is plaintext and the TV lacks an independent karaoke eligibility source. The phone caches TV queue snapshots read-only; V1 queue and playback authority remain intact.
- Added [ADR-017](docs/adr/ADR-017-atomic-tv-queue-foundation.md) and the [Phase 8D report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/48-TV-AUTHORITATIVE-SHARED-QUEUE.md). Thirteen TV JVM tests, the TV debug build, Flutter analysis, three affected Flutter tests and the key-safe mobile debug build passed. Both APKs installed with data preserved. Live emulator regression and actual nonempty-queue TV restart were not verified after repeated TV System UI/launcher ANRs; no full Flutter suite or three-phone session was run.

## Unreleased â€” Phase 8C secure QR and session-code joining, 2026-11-21

- Added rotating short-lived TV QR/code invitations, V2 challenge/proof joining, individually encrypted and persisted participant credentials, member revocation and leave, Android NSD discovery with a local-address fallback, and minimal TV/phone join UI. V1 pairing, search, queue and IFrame playback code remain separate and authoritative; V2 participants remain read-only.
- Added [ADR-016](docs/adr/ADR-016-high-entropy-shared-session-invitations.md) and the [Phase 8C report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/47-SECURE-QR-AND-SESSION-CODE-JOINING.md). One installed phone emulator joined by manual code. TV JVM tests covered three joined simulated participants, distinct credentials, individual leave/revocation, expiry and rate limits. TV tests/debug build, Flutter analysis, two new QR parser tests and key-safe mobile debug build passed; both APKs installed without clearing data.
- Live QR scan, three real phones, physical TV, V2 restart recovery and post-install audible playback remain unverified. The V2 WebSocket remains plaintext and needs transport protection and security review before production multi-user controls. A full Flutter-suite rerun after the last test-only change was skipped at the user's request.

## Unreleased â€” Phase 8B multi-client TV server foundation, 2026-11-21

- Added a version-pinned TV WebSocket v2 route with typed envelopes, independent participant socket registry, per-participant credential lookup, one-use HMAC resume challenge, presence broadcasts, read-only snapshots, heartbeat timeout and bounded in-memory deduplication. Production v2 credential lookup fails closed; public joining and shared queue/playback mutations remain disabled. Version 1 pairing, phone queue authority and official YouTube player are unchanged.
- Added [ADR-015](docs/adr/ADR-015-tv-coordinated-multi-device-session.md) and the [Phase 8B implementation report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/46-MULTI-CLIENT-TV-SERVER.md). Updated protocol/database status and relevant ADR references. No TV database or phone schema migration was introduced.
- Four JVM loopback WebSocket tests passed, including three authenticated test clients, disconnect/reconnect, invalid/expired/revoked credentials, unauthorized commands, duplicates and idle timeout. TV debug build, Flutter analysis and all 75 Flutter tests passed. A final v1 regression check found and fixed v2 idle tracking of v1 sockets. The TV APK installed with data preserved; the phone auto-reconnected without QR and stayed connected beyond the v2 timeout. Emulator checks exercised search, Play Now, Add/Remove/Clear, Play/Pause, Seek, Replay, Next, Stop, visible IFrame frames and a natural Totoy-to-Zombie transition. The owner confirmed audible Zombie backing in a final single-song run. New QR pairing and three-song audio continuity were not retested on this APK.

## Unreleased â€” Phase 8A multi-device architecture audit, 2026-11-21

- Audited the one-phone WebSocket, secure pairing, phone-owned queue/checkpoint, YouTube eligibility, TV playback, current ADRs and Phase 4â€“7.1 evidence. Created [the Phase 8A architecture and protocol plan](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/45-MULTI-DEVICE-ARCHITECTURE-AND-PROTOCOL-PLAN.md) for a future TV-authoritative shared session, version 2 messages, individual credentials, QR/code joining, TV persistence and conflict-safe advancement.
- Linked the proposal from the existing protocol and database documents and updated project status. No application source, database, APK or pairing data changed. Phase 8B awaits architecture review; Phase 7.1 audio and timeout gaps remain open.

## Unreleased â€” Phase 7.1 acceptance evidence, 2026-11-21

- Tested the installed Phase 7 APKs on paired TV and phone emulators. Totoy Bibo, Zombie, and Bahay Kubo advanced after real video endings and the TV returned to IDLE; the owner confirmed sound for the first two but reported Bahay Kubo silent, including on replay. Three-song audible acceptance therefore failed in this pass.
- Verified saved pairing after a data-preserving AVD restart, a controlled link drop with one upcoming song, phone process restart with SQLite queue restoration, Play/Pause, seek, Replay, Next, Stop, Remove, Clear, and development-only IFrame error 150 propagation. The stalled-load timeout, physical TV, and a confirmed audio root cause remain open.
- Flutter analysis and all 75 tests passed. No application source changed or APK was rebuilt. See [Phase 7.1 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/44-PHASE-7-FINAL-ACCEPTANCE.md) for screenshots and the full pass/fail matrix.

## Unreleased â€” Phase 7 search and playback reliability, 2026-11-21

- Let newer karaoke searches supersede slow results, ignore repeated in-flight query taps, and screen obvious lyric-video titles and reaction/live-performance/vlog channels. Human-approved results remain distinct from automatically filtered metadata.
- Unified key-safe Data API error classification for Android key restrictions, quota, rate limits and network failures. Temporary eligibility recheck failures now preserve the current video and upcoming queue.
- Show the last TV playback failure on the phone while retaining playback-ID deduplication and next-song advancement. Added a 45-second TV stalled-load error scoped to the active video; no IFrame audio or player HTML changes.
- Flutter analysis, 75 tests, and both debug APK builds passed; installed on existing TV/phone emulators without clearing data. Live `Zombie` search, advancing TV video, Play/Pause, Â±10-second seek and replay passed. The owner reported silence just after installation, then confirmed audible Zombie backing after both emulators restarted and again during final-APK replay. The intermittent audio cause and physical TV behavior remain open. See [Phase 7 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/43-SEARCH-AND-PLAYBACK-RELIABILITY.md).

## Unreleased â€” 2026-11-21 emulator audio follow-up

- Rebooted the two existing emulators without clearing data, restored ADB forwarding, and observed secure automatic pairing recovery. The owner confirmed audible Narda after reboot, audible Zombie after phone Next, and audible Bahay Kubo after Zombie's natural ending. Captured frames and exact IDs in the [Phase 6.1 follow-up](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/42-AUDIO-CONTINUITY-AND-PLAYBACK-RELIABILITY.md#follow-up-on-2026-11-21-emulator-restart-and-audible-transition).
- Narda was silent before reboot despite an unmuted IFrame and Opus audio track. A temporary IFrame volume refresh did not help. No application source, APK, system volume, or pairing data changed; a permanent cause and fix remain unverified.

## Unreleased â€” Phase 6.1 audio continuity investigation, 2026-11-20

- Reproduced intermittent silence across the approved Totoy Bibo, Zombie, and Bahay Kubo videos, the official YouTube IFrame sample, and, in one session, the independent native Media3 tone. Captured visible emulator frames and human listening results in [the Phase 6.1 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/42-AUDIO-CONTINUITY-AND-PLAYBACK-RELIABILITY.md). Emulator reboot or TV app restart restored some cases but did not reliably restore audio.
- Confirmed silent YouTube playback despite IFrame volume 100/unmuted, Android music volume 12/15, visible hardware-accelerated WebView, Chromium audio focus, and an active AudioFlinger track. The root cause and a permanent application fix remain unverified; player, pairing, and search source were not changed.
- Corrected one queue persistence test to await completion of its asynchronous video send before disposing the controller. Flutter analysis, all 69 tests, TV and key-safe mobile debug builds, and data-preserving emulator installs passed. Both devices remained connected; audible post-install playback was not reconfirmed.

## Unreleased â€” Phase 6 persistent pairing and session recovery, 2026-11-20

- Added Android Keystore encrypted pairing storage for phone and TV, iOS Keychain storage implementation, 30-day expiry, explicit unpair/reset, and HMAC challenge-response resume without retransmitting the stored secret. Protocol version 1, QR initial pairing, search-only UI, official IFrame, and SQLite catalog/queue remain.
- Replaced unbounded phone reconnect attempts with bounded backoff and manual Retry. Added TV listener recovery with `SO_REUSEADDR` after a fast emulator restart exposed a port-8765 bind race. Reconcile current/upcoming through the existing authenticated snapshot; a restarted TV can seek to the last matching position cached by the still-running phone.
- Fixed online Unpair to wait for the TV's `session.revoked` acknowledgment before local deletion. Final APKs passed explicit Unpair, fresh QR pairing, phone restart, temporary link recovery, and TV restart without a subsequent QR scan.
- Flutter analysis and 69 tests pass; TV and key-configured mobile debug APKs built and installed without clearing data. Phone and TV process restarts retained Totoy Bibo plus two upcoming songs; all three advanced on natural endings and returned to IDLE. Remote Pause, Â±10-second Seek, Replay, Next, Stop, Remove, and Clear were exercised on paired emulators. The owner heard Totoy after TV restart but reported Zombie and Bahay Kubo silent, so audible three-song playback did not pass. Physical TV/iOS remain unverified. See [Phase 6 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/41-CONNECTION-RELIABILITY-AND-SESSION-RECOVERY.md).

All significant implemented features and documentation milestones are recorded here. This project has no released application version.

## Unreleased â€” Phase 5 search-only remote, 2026-11-20

- Added phone Play/Pause, Â±10-second Seek, Replay, Next, and Stop beside TV-reported playback status. Stop retains upcoming entries; existing Remove and Clear controls remain. A naturally completed song can be replayed from its optional SQLite queue checkpoint metadata without a schema migration.
- Added playback-ID tagging for current-song commands and TV rejection of stale IDs, while retaining authenticated protocol v1 acknowledgment/idempotency, QR pairing, the official YouTube IFrame player, and Media3 test tone.
- Removed permanent editorial song numbers from public search and queue rows, and replaced TV Songbook/Categories/Recently played placeholder tiles with search, queue, and phone-remote labels. Preserved historical SQLite approval and numbering records. [ADR-013](docs/adr/ADR-013-search-only-remote.md) records the search-only public direction.
- Flutter analysis and all 65 tests pass. Both debug APKs built and installed without clearing data. Paired-emulator Play/Pause, seek, Replay, Next, Stop, Clear, and temporary control-link recovery passed with video frames captured. Audible output in this run, physical TV, and live loading-window races remain unverified. A full phone process exit needed QR re-pair. See [Phase 5 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/40-REMOTE-CONTROL-FUNCTIONALITY.md).

## Unreleased â€” Phase 4.1 queue persistence and three-song validation, 2026-11-20

- Added schema migration 5 for an atomic, revisioned phone queue checkpoint. Migration 6 records the owner's original approval of Zombie `0002`; migration 7 marks its mistyped capital-O video ID unavailable after repeatable IFrame error `150`. Migration 8 records owner-approved Bahay Kubo `0003`; migration 9 records a separate approval of the corrected zero-containing Zombie ID for existing `0002`. Preserved `0001`, permanent numbering, private candidates, and all approval history.
- Restored current/upcoming queue metadata and handled terminal IDs from SQLite on launch, rechecked eligibility before replay, and prevented stale revision writes. Added migration, on-disk reopen, malformed checkpoint and terminal deduplication tests.
- Added `tools/build-mobile-with-youtube.ps1` and a Git-ignored local key file. The script validates the existing key, suppresses key-bearing build output, and built the mobile debug APK. No key was printed or committed.
- Flutter analysis is clean and all 62 Flutter tests pass. The key-configured APK installed without clearing data; all three approved songs appeared in the public songbook. On paired emulators, `0001 â†’ 0002 â†’ 0003 â†’ IDLE` advanced on natural endings without Skip, with actual lyric frames and owner-confirmed audible backing for every song. Controlled socket reconnection retained the current video and one upcoming entry. After phone process death, the current and upcoming records survived in SQLite; TV replayed current from the beginning after TV restart and QR re-pair. Exact-position resume and physical TV behavior remain unverified. See [Phase 4.1 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/39-THREE-SONG-QUEUE-VALIDATION.md).

## Unreleased â€” Phase 4 phone queue and session management, 2026-11-19

- Extended the phone session queue with separate current/upcoming entries, duplicate and 30-entry limits, Play Now, Remove, Clear, Skip, and single advancement on matching IFrame `ended` or terminal `error` events. Rechecked eligibility before loads and reconnect recovery.
- Added tagged `youtube.load`/`playback.status`, authenticated revisioned `session.snapshot`, TV current/upcoming mirror, error/stop handling, and pending WebView load cancellation while preserving the official IFrame, QR pairing, Media3 tone and SQLite approval history.
- Added focused tests and protocol documentation. Flutter analysis, all 59 tests, both debug builds, paired emulator `0001` queue mirror, actual lyric frames, owner-confirmed audio, controlled socket recovery, and Skip-to-idle results are detailed in [the Phase 4 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/38-QUEUE-AND-SESSION-MANAGEMENT.md). Three consecutive real karaoke songs and physical TV behavior remain unverified.

## Unreleased â€” Android TV YouTube audio investigation, 2026-11-19

- Added TV IFrame volume, mute, state, visibility, and Android music-stream diagnostics without changing the official player, pairing, protocol, or mobile app. TV debug build, Flutter analysis, and all 48 Flutter tests passed.
- Compared native Media3 tone, official YouTube sample, and karaoke under default, WASAPI, and DirectSound emulator audio backends. WASAPI produced an owner-confirmed native tone, but YouTube audio remained silent in the final check; DirectSound was silent for both. The exact cause and physical TV behavior remain unverified. See [the investigation report](docs/37-YOUTUBE-AUDIO-DIAGNOSIS.md).

## Unreleased â€” direct YouTube karaoke search, 2026-11-19

- Restored emulator pairing after the search-first phone layout moved the connection line offscreen. The existing QR helper now accepts the visible connected song-search status; both emulators showed connected and ADB forwards were present. No application source or APK changed for this helper fix.
- Accepted [ADR-012](docs/adr/ADR-012-direct-filtered-youtube-search.md), partly superseding ADR-011's approved-only public search while retaining its SQLite approved song and review records.
- Made a single search field the connected phone's main interface. Removed public category, suggestion, and song-number browsing; retained the queue and paired remote. Ordinary queries expand to karaoke-specific YouTube searches with an adaptive call limit. Strict title/query screening, ID deduplication, and current `videos.list` public/embed/region checks gate automatically filtered results, which are visibly distinguished from human-approved songs.
- Recheck live eligibility before queue insertion and Play Now; only active-search result objects or eligible approved catalog records can enter the public queue. Existing song `0001`, SQLite migrations, private review flow, authenticated WebSocket, and TV IFrame source are unchanged.
- Flutter analysis, all 48 tests, and mobile debug build passed. Final phone APK installed without clearing data; camera-free QR pairing, approved song search, queue insertion, TV command acceptance, and visible timed lyrics passed on emulators. The owner confirmed sound in the earlier run before the last metadata-guard rebuild. The APK has no Data API key, so real live search and automatically filtered result playback remain unverified. See [validation report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/36-DIRECT-YOUTUBE-KARAOKE-SEARCH.md).

## Unreleased â€” Phase 3 smart karaoke discovery, 2026-11-18

- Public songbook search now reads only eligible approved SQLite entries by ordinary title, artist, or permanent number. Added approved-only suggestions and category entry points, with a clear verified-empty state.
- Added debug-only karaoke query expansion, video-ID deduplication, obvious non-karaoke metadata screening, and a human review form with official TV IFrame preview. Approval/rejection records reviewer, reason, and date; new song creation and approval are transactional. No candidate is automatically approved.
- Preserved song `0001`, the authenticated phone-to-TV path, TV player, SQLite schema, and API-key mechanism. Flutter analysis and all 39 tests passed; mobile and TV debug APKs built. Emulator QR pairing, public search, queue, and visible TV video frames passed. Live API discovery was not tested with the keyless APK; current-run audio and physical TV remain unverified. See [Phase 3 results](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/35-SMART-KARAOKE-DISCOVERY.md).

## Unreleased â€” Phase 2 first karaoke song review, 2026-11-18

- After the owner explicitly approved Harana Karaoke `zF0fItihuAo` for existing song `0001`, added SQLite migration 4 with a second immutable approval event and available video row. Global remains unavailable with its original approval history intact. Fresh and version-1 upgrade tests passed.
- Built and installed the v4 phone APK without clearing data; restored authenticated QR pairing. Public search returned `0001 Â· Totoy Bibo` with Harana, queue insertion passed, and Play Now displayed changing lyrics for Harana's exact ID in the TV IFrame with 249.4-second reported duration. The owner personally confirmed audible backing during this public playback. Flutter analysis and all 35 tests passed, including installed v3â†’v4 upgrade coverage. Physical TV and current `videos.list` checks remain open.
- Found two Totoy Bibo candidates through the previously installed phone's live Data API search. The owner personally confirmed Global KaraokeyTV's backing, lyrics, picture and sound, then explicitly approved video `ki6GPleDNPg` for permanent song `0001`. Harana's audio was initially unverified, then confirmed after the emulator reboot described below.
- Added a debug-only private candidate review view. SQLite migration 2 records the OPM song, both candidates, and the immutable owner approval. Approved local songbook search works without a Data API key, and permanent numbers display with four digits.
- The intermediate phone build found and queued `0001`, but the TV IFrame then returned error `150` on two loads. Migration 3 marks the approved video unavailable; the final phone build hides it from public search and queue while preserving its number and review record. The official IFrame sample played in the same TV app. No current successful Global playback is claimed.
- Flutter analysis, 34 tests, both debug builds, final phone installation, fail-closed UI, and final QR re-pairing passed. Adjusted the emulator QR helper and captured review/failure evidence. The current installed APK has no Data API key; source integration remains. See [the review report](docs/34-FIRST-KARAOKE-SONG-REVIEW.md).
- Retested Harana and previewed CoverStudio's Totoy Bibo karaoke video in the official TV IFrame. Both rendered changing lyrics, but the project owner reported silence during that emulator session. CoverStudio remains an observed candidate outside the phone database pending audible playback and current metadata checks.
- Rebooted both emulators after the official YouTube sample also proved silent. Preserved AVD data, restored the ADB bridge and QR pairing, and confirmed an audible generated test tone. In the recovered audio session, the project owner heard Harana's backing track; TV pause, seek and resume passed. The owner then explicitly approved that video for the same permanent song number.

## Unreleased â€” Phase 1 karaoke catalog foundation, 2026-11-18

- Accepted [ADR-011](docs/adr/ADR-011-karaoke-only-catalog.md), partly superseding ADR-009's phone-owned public song-file route while retaining phone catalog/queue authority and TV playback/display responsibility.
- Added phone SQLite schema version 1 for permanent immutable song numbers, eleven category labels, private discovery candidates, approved karaoke videos, and immutable approval/rejection/revocation events. The public catalog starts empty.
- Gated search display, session queue insertion and playback by approved-catalog eligibility. Restricted the arbitrary YouTube ID diagnostic to debug builds. Preserved the existing paired WebSocket command and TV IFrame player.
- Added SQLite constraint/migration, controller and widget tests. See the [Phase 1 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/33-KARAOKE-CATALOG-FOUNDATION.md) for exact files, validation and limits.

## Unreleased â€” YT-02 YouTube Songbook and initial phone queue, 2026-11-18

- Added user-initiated YouTube Data API v3 search, original-result metadata display, Android app identity headers, safe error states and a session-memory phone queue with duplicate protection, removal, Play Now and queued Play through the existing acknowledged `youtube.load`. No TV source or protocol changes.
- Flutter analysis, 17 tests, keyless mobile debug build and unchanged TV debug build passed. Updated phone APK paired with the TV emulator and preserved the manual YT-01 video path. The keyless Songbook displayed its configuration message; live search and result-to-TV playback remain blocked because no API key is configured. See the [YT-02 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/32-YOUTUBE-SONGBOOK-IMPLEMENTATION.md).

## Unreleased â€” YT-01.2 physical-device test preparation, 2026-11-18

- Inspected current TV and mobile debug APKs, their versions and hashes. ADB detected only the two emulators, so no physical Mi TV Stick/phone installation or compatibility test was performed.
- Added the [physical-device test matrix and exact setup procedure](docs/31-YOUTUBE-PHYSICAL-TV-VERIFICATION.md). All physical test results remain blocked; application source and protocol are unchanged.

## Unreleased â€” YT-01.1 black-player diagnosis, 2026-11-18

- Found that the Android TV WebView reported a 500 Ã— 281 CSS pixel viewport while its page and YouTube iframe computed to 0 px high. The bundled page now sizes them to the measured viewport height in pixels on ready and resize; actual video frames appeared in a visible software-rendered TV emulator.
- Explicitly enabled hardware acceleration in the TV manifest and added bounded WebView console, resource-error, version and layout diagnostics. Runtime confirmed hardware acceleration, no software layer, official controls/branding, Pause/Seek and preservation of the Media3 phone tone.
- Corrected the emulator pairing helper's status check so `DISCONNECTED` cannot produce a false pass.
- Rebuilt the TV debug APK and ran the unchanged mobile debug build; Flutter analysis and seven tests passed. [YT-01.1 evidence](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/30-YOUTUBE-WEBVIEW-RENDERING-DIAGNOSIS.md) includes visible emulator and TV captures. A user confirmed hearing sound from the emulator. Physical TV playback remains unverified.

## Unreleased â€” YT-01 official YouTube IFrame proof, 2026-11-18

- Accepted [ADR-010](docs/adr/ADR-010-official-youtube-iframe-tv.md) for the official IFrame playback route. Added the TV WebView/Compose player and bundled HTML, an authenticated protocol-v1 `youtube.load` command with existing acknowledgements and deduplication, and temporary phone URL/ID input through the existing socket.
- Preserved QR pairing, phone-hosted Media3 test tone, Commons proofs, heartbeat and reconnection code. Added focused URL/ID tests and [YT-01 emulator evidence](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/29-YOUTUBE-IFRAME-PROOF.md).
- Final TV and mobile debug builds, Flutter analysis and seven tests passed. On paired emulators, the IFrame API reported player state, duration, time and seek changes; switching between YouTube and phone tone retained the original controls. ADB screenshots show a black video rectangle, so visible frames, audible sound and physical TV playback remain unverified.

## Unreleased â€” Phase 2A architecture plan, 2026-11-17

- Accepted [ADR-009](docs/adr/ADR-009-phone-library-tv-playback.md), superseding ADR-008's primary media/storage and TV queue decisions while retaining karaoke-first and per-source rights safeguards. The phone now owns authorized files, metadata, lyrics and queue; TV is playback/display only.
- Added the [Phase 2A repository audit and vertical-slice plan](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/27-PHONE-LIBRARY-TV-PLAYBACK-PLAN.md), covering reuse of the tone host, QR/WebSocket and Media3 paths, proposed SQLite/queue/lyrics/cache designs, and explicit test gates. Marked older online-first and TV-owned queue proposals historical in related docs.
- Documentation only: no app source, dependencies, schema, wire messages, song assets or runtime behavior changed; prior Phase 1B build/test results were not rerun.

## Unreleased â€” Phase 1B, 2026-11-17

- Validated [Thoughtness.ogg](https://commons.wikimedia.org/wiki/File:Thoughtness.ogg) as a separately licensed CC0 instrumental candidate; its original URL returned HEAD 200 and bounded HTTP 206, but TV Media3 received HTTP 429 on a later range and could not prepare. [Phase 1B report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/23-PHASE-1B-SOURCE-VALIDATION.md) records the limits without claiming audible playback.
- Added a second fixed-source proof choice and file-specific metadata/attribution checks to the TV app. Preserved the original Commons choice and phone test tone; no catalog or mobile source changes.
- Re-ran both debug builds, Flutter analysis and five tests. On current emulators, QR pairing, phone hosting, tone preparation, phone Play/Pause/seek, TV seek, and HTTP 200/206 regression passed. Updated the pairing helper to find the migrated Gradle cache.

## Unreleased â€” 2026-11-17

- Accepted [ADR-008](docs/adr/ADR-008-online-first-karaoke-providers.md) for online-first, karaoke-first, free source-provider playback with metadata-only SQLite; marked ADR-003/004 superseded and aligned current architecture/storage/rights/roadmap notes.
- Added a one-file Commons TV Media3 proof: exact Commons `imageinfo` identity/license review, original Ogg source, bounded HTTP range data source, visible attribution, play/pause/seek controls, reported Media3 duration, and specific HTTP error display. The prior paired phone tone remains available.
- Built and installed the TV APK on the API 36 TV emulator. A 4 KiB HTTP range test returned `206`; both the initial Media3 request and a bounded retry after Wikimedia's `429` / `Retry-After: 600` failed. Successful in-app playback, seeking, audible audio, and duration accuracy are not claimed. See [proof report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/22-COMMONS-MEDIA3-PROOF.md).
- Re-ran unchanged mobile checks: Flutter analysis clean, five tests passed, debug APK built. No mobile source file changed.

## Unreleased â€” 2026-11-16

- Implemented Phase 0.5C Android emulator prototype: short-lived QR pairing, WebSocket heartbeat and acknowledged play/pause/seek, bounded command deduplication, controlled session resume, original generated WAV hosting with authenticated HTTP `GET`/`HEAD` and byte ranges, and TV Media3 playback with status and error display.
- Added emulator-only ADB bridge and pairing/test helpers, QR image-scan fallback for emulator testing, five Flutter tests, and [integration evidence](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/20-EMULATOR-INTEGRATION-FEASIBILITY.md). Both debug APK builds, Flutter analysis/tests, emulator pairing, `200`/`206` playback, seeking, disconnect, and controlled recovery passed. Live camera, physical devices, Android background host, and iOS remain unverified.
- Initialized the Flutter Android/iOS project `koke_mobile` and native Kotlin/Compose Android TV project `com.koke.tv` with honest starter screens and planned-feature labels.
- Added draft shared JSON contracts and TV emulator screenshots; verified TV APK build, install, launch, D-pad/OK/Back and injected Tab focus. Flutter analysis, widget test, and mobile debug APK build pass after the approved NDK 28.2.13676358 installation. Mobile phone runtime remains unverified.
- Audited the newly installed Flutter, Dart, Android Studio, SDK, emulator, JDK, ADB, and VS Code extensions; recorded unresolved Command-line Tools, license, `PATH`, and TV image setup in `docs/18-DEVELOPMENT-ENVIRONMENT.md`.
- Added `PROJECT_STATUS.md` and reserved `prototypes/phase-0.5/` without creating application code.
- Established the Git repository, Phase 0 layout, project documentation, initial ADRs, and completeness report.
- Recorded unverified device, format, and iOS background-hosting assumptions.
