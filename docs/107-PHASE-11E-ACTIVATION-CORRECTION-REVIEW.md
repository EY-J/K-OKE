# Phase 11E — activation correction investigation and security review

**Status (2026-12-04): Approved replacement design implemented and source/build verified; physical-device acceptance remains open.** The investigation below records the earlier blocked state. [ADR-028](adr/ADR-028-automatic-tv-session-readiness.md) supersedes that policy after the owner's explicit approval.

## Implemented correction after explicit approval

- The TV opens a session only when the encrypted member store is genuinely new, the authority marker is not blocked, TLS and the TV API configuration exist, the eligibility registry is readable (including an empty registry), and the Owner PIN store is not unreadable. A normal restart restores the existing session; a corrupt member file or missing file with its Keystore marker is retained and cannot auto-open. An explicitly ended session stays closed until the TV owner reopens it with the administrative PIN.
- Once pinned WSS starts, the TV activates its existing one-way V2 marker after queue/player and verifier readiness checks. It publishes authoritative mode to connected phones; new joins/resumes also get it in their snapshots. The obsolete **Activate playback** action is gone. Owner PIN remains for enrollment, reopening, ending, and now individual phone revocation after TV-local confirmation.
- For production open-karaoke adds, the TV fetches `videos.list` status, content details and snippet with its restricted local API key. Public/processed/embeddable status, independently returned karaoke-related title/channel and revocation are required. Phone title/channel/approval fields are ignored for persistence. The request runs on a bounded single worker off the synchronized WSS hub; the existing authenticated command and queue revision checks run again at commit. A failed or ambiguous API response rejects the add without changing the queue.
- The empty approved-video registry is valid. An unreadable registry remains fail-closed. QR expiry, shared PIN, individual credentials, certificate pinning, replay and revision checks, durable queue/current playback, and official IFrame playback remain in place.

## Changed files

TV source: `MainActivity.kt`, `PairingServer.kt`, `SecureV2MemberStore.kt`, `V2JoinAuthority.kt`, `TvSessionAuthority.kt`, `V2SessionHub.kt`, `TvSharedQueue.kt`, `TvYouTubeAvailability.kt`, `TvKaraokeRegistry.kt` under `tv_app/app/src/main/java/com/koke/tv/`.

Focused tests: `TvSessionAuthorityTest.kt`, `V2JoinAuthorityTest.kt`, `TvSharedQueueTest.kt`, `TvYouTubeAvailabilityTest.kt`, `TvKaraokeRegistryTest.kt`, `V2SessionHubSocketTest.kt` under `tv_app/app/src/test/java/com/koke/tv/`.

Current documentation: `docs/adr/ADR-028-automatic-tv-session-readiness.md`, `docs/adr/ADR-025-v2-only-session-and-v1-retirement.md`, `docs/adr/README.md`, `docs/05-API-AND-COMMUNICATION.md`, `docs/06-CONNECTION-GUIDE.md`, `docs/07-USER-GUIDE.md`, `docs/105-CHATGPT-PROJECT-CONTEXT.md`, this report, `README.md`, `AGENTS.md`, `PROJECT_STATUS.md`, and `CHANGELOG.md`.

## Actual validation and release artifact

- Local TV YouTube key configuration exists and passed the key-safe script's format check. Its value was not printed. The existing external TV release signer validated with exit code 0; no credentials or private key material were printed or copied into the repository.
- Final focused TV JVM run: **45 tests passed** across seven suites, including fresh/closed/corrupt session behavior, readiness, independent metadata rejection, revocation fail-closed behavior, Owner PIN, two-guest Add/Remote, and a pending Add retry while another phone receives a snapshot. No Flutter code changed, so no Flutter build or test was run.
- The final release build used `tools/release-signing-local.ps1 -App TV -Action Build`, which calls the existing key-safe TV script. The corrected production APK passed `apksigner verify` (v1 and v2 schemes) and `aapt` package inspection: `com.koke.tv`, version `0.5.0`, code `1`, **7,354,236 bytes**, SHA-256 `80DFA22B04EF834877BDC90ABAE5036E6EA980B8969B1D2D9A2A88239F4DBF8D`. Its DEX contains the new verification and Owner PIN revocation markers. Output: `tv_app/app/build/outputs/apk/release/app-release.apk`.
- The release build was run three times: an initial passing build, a passing rebuild after the unreadable-Owner-PIN readiness correction, and the final passing rebuild after the pending-request correlation correction. The final artifact above is newer than every changed TV source file. No APK was installed.

## Remaining acceptance

Verify on physical Android TV and Android phones: first launch shows a fresh QR/PIN; two guests join with certificate pinning; both receive active authority; each sets a singer nickname, adds a real eligible video, and uses Remote; TV picture and audible karaoke are independently confirmed; a private/unembeddable/non-karaoke ID is rejected; restart preserves the session and queue; intentional End stays closed; Owner PIN protects Revoke and End. The release certificate must be allowed by the Google Cloud Android restriction for the TV YouTube key. Source-level tests and build success do not prove live API acceptance or playback.

## Confirmed runtime sequence

`MainActivity.onCreate` constructs `PairingServer` and starts only the V2 secure listener. `PairingServer` restores `V2JoinAuthority` from the encrypted member store. A fresh store has no open session: `V2JoinAuthority.openSession` is called only through `PairingServer.openSharedSessionOnTv`, which first authenticates the administrative Owner PIN. Opening creates a new session ID and separate six-digit shared PIN. Once WSS is ready and the session is open, `v2Invitation` publishes the current certificate-bound QR. The invitation lasts ten minutes; the join challenge, proof, shared PIN, individual credential, authenticated resume and expiry checks remain separate from playback authority.

The Join screen's conditional TV-local actions are enrollment, session opening and activation. `PairingServer.activateV2OnTv` requires the Owner PIN and calls the persisted one-way `TvSessionAuthority.activateV2` latch. Its readiness predicate also requires WSS, TV API-key configuration, no V1 controller, and `TvKaraokeRegistry.hasCurrentApprovedVideo`. A fresh registry has no approved record and the Owner Review UI was retired, so the latch cannot activate. `V2SessionHub` can authenticate a joined phone but rejects queue and remote writes until authority is active.

`TvSharedQueue` has an existing `openKaraoke` path. It checks the video-ID shape, bounded title/channel, karaoke-related terms, obvious non-karaoke titles and revocation; queue revision, requester ownership, command replay and FIFO protections also remain. That path currently derives the title/channel from **phone-supplied metadata**. It does not call the independent TV YouTube API verifier on each open-search submission. The existing `TvYouTubeAvailabilityVerifier` can check public, processed, embeddable and region availability for an ID, but it currently fetches no YouTube snippet title/channel. ADR-024 explicitly records the metadata-provenance limitation.

## Historical approval pause (superseded by the owner's explicit approval)

The proposed first production edit changed `TvCutoverReadiness` so an open session and available validator would replace the Owner PIN authorization and pre-approved-video predicates. **Automatic approval review rejected that exact patch**: it would remove the Owner PIN prerequisite from the persisted production write authority and weaken a security boundary without an approved replacement design. The reviewer explicitly prohibited routing around the rejection. Inspection confirmed the patch was not applied; the original predicates remain.

The task also directs us to stop if separating session readiness from individual eligibility would weaken a security gate. Merely enabling the current phone-metadata `openKaraoke` path for fresh production sessions would do that: an authenticated participant could label a different video ID as karaoke. Automatic initial session opening also needs a reliable distinction between a never-created session and an unreadable/previously ended encrypted store. `SecureV2MemberStore.load` currently deletes an unreadable store, so treating a resulting empty store as a fresh install could unexpectedly create a replacement session. These are concrete security/lifecycle prerequisites, not missing UI wiring.

## Smallest safe design for explicit approval

1. **Supersede ADR-025's owner-activation policy** with an accepted design for automatic production readiness. Keep the administrative Owner PIN for privileged end/revoke actions. Specify whether an explicitly ended session stays closed across process restarts; never silently reinterpret corrupt persisted state as a fresh installation.
2. Add a fail-closed fresh-install signal to the encrypted member store. Only a genuinely never-created store may auto-open a new session. Preserve the existing session ID, shared PIN, participant credentials and queue on ordinary process restart; rotate credentials only for a deliberately new session.
3. Activate the one-way TV authority latch only after an open session, ready pinned-WSS listener, TV API configuration, durable queue/player and eligible-video validation infrastructure are confirmed. No phone message may activate it, and blocked/corrupt latch state must remain blocked.
4. Before a new video enters the authoritative queue, fetch **TV-owned** YouTube metadata for its ID using the existing restricted TV API path, validate public/processed/embeddable availability, screen the returned title/channel for karaoke relevance, and enforce revocation. Reject missing, ambiguous or failed responses. Do not accept a participant's title/channel or `approved` flag as independent proof. Keep command ID, revision, ownership, capacity and FIFO checks unchanged. Design this check without blocking the synchronized WebSocket hub during a network request.
5. Broadcast the resulting authoritative mode to connected phones and include it in join/reconnect snapshots. Remove the obsolete TV activation button only after automatic readiness and fail-closed error states have focused tests.

This was the proposed design at the approval pause. The owner explicitly approved it, and the implementation and validation are recorded above.

## Required focused validation once the design is approved

- Fresh never-created TV store auto-opens; a corrupt or explicitly ended store does not silently reopen.
- QR, dynamic PIN, expiry, rotation, old-session rejection and authenticated resume remain intact.
- Empty approved-video registry and empty queue do not block session creation or first independently verified karaoke submission.
- Invalid, unavailable, unembeddable, revoked and ambiguously described videos fail closed, including forged phone metadata.
- Two authenticated phones can add eligible songs in FIFO order; unauthenticated phones cannot mutate or use Remote.
- Stale revisions, replayed commands, requester ownership, session isolation, backpressure and restart recovery remain intact.
- Release-signing validation, one TV production APK build, and APK signature/metadata checks happen only after focused tests pass. Physical-device pairing, playback picture/audio and multi-phone reliability remain separate acceptance tests.

## Historical validation before approval

Read-only source inspection covered `MainActivity.kt`, `PairingServer.kt`, `TvSessionAuthority.kt`, `TvSharedQueue.kt`, `V2SessionHub.kt`, `V2SecureServer.kt`, `V2Protocol.kt`, `V2JoinAuthority.kt`, `SecureV2MemberStore.kt`, `TvKaraokeRegistry.kt`, `TvYouTubeAvailability.kt`, ADR-024/025 and focused TV tests. Git status and the original source predicates were checked after the rejected patch; **no application source was modified or staged**. No JVM/Flutter test, static analysis, signing validation, APK build, signature verification or installation was run because the requested production change was blocked before implementation. The previous release artifact was untouched.

**Historical status before approval:** The old source still required a TV-local owner action and approved-video record. The approved Phase 11E source and production APK above remove that deadlock; live physical-device acceptance is still pending.
