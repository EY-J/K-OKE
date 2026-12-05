# Phase 8J.14 — V2-only architecture and V1 retirement

**Status (2026-11-23): Source migration and local validation complete; final live acceptance pending installation.** This report follows [ADR-025](adr/ADR-025-v2-only-session-and-v1-retirement.md). The user prohibited APK installation for this phase. The previously installed emulator APKs therefore cannot establish that the new UI, owner activation, and retired endpoint work live.

## Runtime architecture

- The phone normal screen has one V2 pinned-WSS connection, karaoke-only YouTube search, TV-owned shared queue, and revisioned remote. It no longer starts a V1 connection or phone-owned playback queue. Existing phone SQLite catalog/review data and queue checkpoint files remain on disk, but no normal UI reads them as session authority.
- The TV starts only `V2SecureServer` on WSS port 8766. It never binds the former plaintext V1 port 8765. The WSS listener rejects protocol-version-1 frames. Android cleartext traffic is disabled in both manifests. No V1 fallback is present.
- The TV owner panel provides TV-local PIN enrollment, opening/ending the shared session, QR rotation, participant revocation, human review/revocation, and **Activate shared playback**. The activation uses the existing one-way authority marker and still requires the owner PIN, ready pinned WSS, configured TV API key, at least one TV-reviewed video passing independent TV availability checking, and no V1 controller. Debug test writes remain separate from production owner activation.
- Before the first activation, the TV owner can enter a video ID with the D-pad and preview it in the existing official IFrame player after PIN authentication. Preview does not queue or approve the video. Human review and explicit owner approval remain separate. The TV queue, playback state, revisions, approval and participant records remain in their existing stores.
- A new atomic file holds only the public TV identifier. On an existing installation, it is read once from the old Keystore-protected pairing file without importing V1 session credentials. Unreadable identity or existing V2 members without an identity fails closed to avoid silently changing the certificate-pinned TV identity.

## Source changes

TV: `PairingServer.kt`, `MainActivity.kt`, `TvIdentityStore.kt`, `LegacyTvIdentityReader.kt`, `TvKaraokeRegistry.kt`, `TvSessionAuthority.kt`, `TvV2DebugWriteGate.kt`, `V2SecureServer.kt`, `AndroidManifest.xml`, `app/build.gradle.kts`, and focused TV tests. Retired TV source: `SecureTvPairingStore.kt`, `CommonsKaraokeSource.kt`, `CommonsRangeDataSource.kt`. The official IFrame asset and TV availability verifier are unchanged.

Phone: `lib/main.dart`, native `MainActivity.kt`, `AndroidManifest.xml`, V2/widget tests. Retired phone V1 source: `connection.dart`, `pairing_credentials.dart`, `media_host.dart`, `SecurePairingStorage.kt`, `session_queue.dart`, `session_queue_store.dart`, `songbook_controller.dart`, `songbook_section.dart`, `candidate_review_section.dart`, and their V1-only tests. Search implementation, V2 transport, API identity, certificate pinning, and historical SQLite migrations remain.

The iOS runner no longer registers the obsolete V1 Keychain pairing channel; saved Keychain items are not deleted. Its local-network usage text now describes shared joining. **iOS V2 remains unsupported:** no native pinned-WSS/secure-credential bridge is implemented or tested on iOS. The V2-only Android APKs remain the supported target for this phase.

Exact active code and test paths changed: `tv_app/app/src/main/java/com/koke/tv/{PairingServer,MainActivity,TvIdentityStore,LegacyTvIdentityReader,TvKaraokeRegistry,TvSessionAuthority,TvV2DebugWriteGate,V2SecureServer}.kt`, `tv_app/app/src/main/AndroidManifest.xml`, `tv_app/app/build.gradle.kts`, `tv_app/app/src/test/java/com/koke/tv/{TvSessionAuthorityTest,TvV2DebugWriteGateTest,V2SessionHubSocketTest}.kt`, `mobile_app/lib/main.dart`, `mobile_app/android/app/src/main/kotlin/com/koke/mobile/MainActivity.kt`, `mobile_app/android/app/src/main/AndroidManifest.xml`, `mobile_app/ios/Runner/{AppDelegate.swift,Info.plist}`, and `mobile_app/test/{shared_session_test.dart,widget_test.dart}`. The retired source and tests are listed above; no generated assets were checked in.

Exact documentation paths changed: `README.md`, `PROJECT_STATUS.md`, `CHANGELOG.md`, `docs/04-DATABASE-DESIGN.md`, `docs/05-API-AND-COMMUNICATION.md`, this report, `docs/adr/README.md`, ADR-005, ADR-009, ADR-014, ADR-015, ADR-019, ADR-023, ADR-025, `shared/README.md`, and `shared/PROTOCOL-DRAFT.md`.

The working tree predates Git tracking in this workspace: `git status` lists the top-level project paths as untracked and `git diff` cannot represent the before/after changes. Existing source was inspected before editing; retired source was backed up to the local temporary directory. No app data or signing material was removed.

## Validation

| Check | Result |
| --- | --- |
| TV JVM tests, including V2 join, queue, playback, authority and retired-version frame rejection | PASS; 63 tests, zero failures, `:app:testDebugUnitTest --offline --quiet` |
| Focused Flutter V2, widget, search and API tests | PASS; 30 tests |
| Flutter analysis | PASS; no issues |
| TV key-safe debug APK | PASS; `tv_app/app/build/outputs/apk/debug/app-debug.apk` (9,790,204 bytes) |
| Phone key-safe debug APK | PASS; `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` (182,462,124 bytes) |
| New APK QR/PIN join, owner activation, two-phone state convergence, V1 port closure on emulator | NOT TESTED; no APK installation authorized |
| Physical Android TV and iOS V2 | NOT TESTED; iOS bridge not implemented |

An initial focused Flutter test invocation named two nonexistent subdirectories and failed to load those paths. The corrected invocation passed all 30 actual tests. The installed TV APK's static strings confirmed the old pairing file name and Keystore alias used by the read-only identity migration; no credential or key was printed.

Final static source search found no plaintext V1 listener binding, V1 phone connection construction, V1 pairing request, or `ws://` URL in active TV or phone source. Both key-safe builds used existing Git-ignored configuration and did not print key values. No APK was installed.

## Remaining acceptance work

Install the built APKs **without clearing data** when authorized. On the TV, use the owner panel to confirm saved owner enrollment, open a shared session, inspect and approve a video if required, then activate shared playback. Join two phones using the fresh QR and shared PIN. Confirm both receive the same TV queue/playback revisions after Add, Play, Pause, Next, restart, and reconnect. Verify that port 8765 refuses connections and WSS port 8766 rejects V1 frames. Confirm video and sound separately on the actual TV. Do not proceed to Phase 9 until these checks pass.
