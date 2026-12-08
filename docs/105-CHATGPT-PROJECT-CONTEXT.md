# K-OKE project context for ChatGPT

**Updated:** 2026-12-08. This is a guide to the current implementation, not a replacement for source inspection. Read it before proposing a change, then check the affected source, tests, `PROJECT_STATUS.md`, and the relevant accepted ADRs. Older phase reports often describe designs that were later superseded.

## How to use this file

When starting a new ChatGPT coding conversation, attach this file or say:

> Read `docs/105-CHATGPT-PROJECT-CONTEXT.md`, `AGENTS.md`, and `PROJECT_STATUS.md` first. Inspect the relevant current source and tests before changing functionality. Preserve K-OKE's V2 TV authority, security checks, application data, and official YouTube player. Tell me what was actually tested and what still needs device verification.

For a proposed improvement, give ChatGPT the user-visible problem, affected screen or action, expected behavior, device/emulator role, and any screenshot or reproducible error. The guide is intentionally free of API keys, PINs, invitation payloads, and participant credentials.

Useful request format:

> Improve **[screen or action]**. Current behavior: **[...]**. Expected behavior: **[...]**. Reproduce on **[device/role and steps]**. Preserve **[specific working flows]**. Inspect the guide and relevant current source first; implement the smallest safe change, run focused tests, and distinguish emulator evidence from physical-device evidence.

## Product at a glance

K-OKE is an Android karaoke system with two applications:

| Application | Role | Current technology |
| --- | --- | --- |
| `mobile_app` | Phone UI for YouTube karaoke search, offline Songbook browsing, Discover suggestions, shared queue, remote, and connection | Flutter/Dart, Android platform bridge, local SQLite |
| `tv_app` | Shared-session host and sole authority for queue and playback; displays official YouTube video | Kotlin/Jetpack Compose, pinned WSS server, persistent TV state, Android WebView with official YouTube IFrame Player API |

The **current runtime is V2-only**. The V1 plaintext listener and phone-owned playback queue are historical. Do not add a V1 fallback or give a phone independent authority over the active queue. See [ADR-025](adr/ADR-025-v2-only-session-and-v1-retirement.md) and [the V2 retirement report](70-V2-ONLY-ARCHITECTURE-AND-V1-RETIREMENT.md).

## Normal user flow

1. A genuinely fresh TV automatically opens its session and displays a certificate-bound QR invitation and separate six-digit guest PIN when pinned WSS is ready. The QR lasts ten minutes; expiry rotates only the QR, while **New Invitation** changes both QR and guest PIN without ending established connections. The TV activates production V2 authority only when its listener, restricted API key, readable eligibility registry, and durable queue/player are ready. An intentionally closed, healthy session can be reopened locally on the TV without an Owner PIN. A corrupted member store fails closed; see [ADR-028](adr/ADR-028-automatic-tv-session-readiness.md) and [ADR-030](adr/ADR-030-owner-pin-retirement.md).
2. A phone scans the TV QR and enters the shared PIN. It verifies the TV's pinned TLS identity, joins over WSS, and stores its individual credential securely for reconnection. Multiple authenticated phones can join the same session. Each phone may retain only one TV ID and session ID pairing; another TV or an unconfirmed new session requires manual Unpair. After the original TV confirms its session expired over the saved certificate pin, the Phone securely clears that pairing and may join its fresh session. A network outage never authorizes automatic deletion. Refreshed same-session QR invitations and authenticated resume remain available. Unreadable pairing data fails closed.
3. One TV-owned session-wide activity timestamp is updated by authenticated user karaoke actions and actual playback start/end. After 24 hours idle, the TV atomically invalidates old members, clears the old queue and generates a new session/QR/guest PIN. Connected phones receive `SESSION_EXPIRED`; offline phones receive it on pinned WSS resume. Heartbeats, reconnects and QR rotation do not keep a session alive. See [ADR-031](adr/ADR-031-session-inactivity-expiration.md).
4. A phone searches ordinary titles/artists. The existing YouTube Data API search expands and screens karaoke-related results. The phone can also browse the offline numbered Platinum Songbook or Discover suggestions; selecting a Songbook entry launches the same karaoke search, not direct playback.
5. An authenticated phone sends a revisioned V2 queue or remote command. The TV validates the command, updates its durable shared state, and broadcasts authoritative snapshots to every phone. The phone displays that state; it does not optimistically become the authority.
6. When a first song is added to an idle active session, the TV durably promotes it to current and loads it. A real IFrame `PLAYING` event confirms playback. On natural `ENDED`, the TV promotes the next entry exactly once; an empty queue returns to idle. Remote actions include Play/Pause, seek, Replay, Next, Stop, remove, reorder, and clear upcoming.

See [ADR-024](adr/ADR-024-open-karaoke-shared-playback.md), [ADR-028](adr/ADR-028-automatic-tv-session-readiness.md), and [the first-song playback report](103-AUTOMATIC-FIRST-SONG-PLAYBACK.md). The open-search policy does **not** require manual owner approval for every playable result. Before a new queue add, the TV independently fetches that video ID's public/processed/embeddable status and title/channel and screens the TV-returned metadata for karaoke relevance. It rejects malformed, unavailable, region-ambiguous, API-failed, or revoked videos. Metadata cannot prove genuine karaoke audio; the IFrame may still fail to load. The legacy Owner Review and Owner PIN controls are retired. Manage Phones is view-only; no guest has session administration rights.

## Ownership and safety boundaries

- **TV owns:** active session, participant authentication, durable upcoming queue/current song, queue and playback revisions, playback ID, player lifecycle, and authoritative snapshots. Queue-to-current handoff must remain atomic and restart-safe. Duplicate and stale commands/events must not advance twice.
- **Phones own:** user search, Songbook UI/data, local presentation and a synchronized cache of TV state. A phone must refresh from the TV after reconnect and use the TV's latest authoritative revisions before sending controls.
- **Transport:** V2 uses WSS with TV certificate pinning. The TV's private key, participant credentials, guest PIN verifier, and local API keys must stay protected. Do not log secrets or weaken authentication, expiry, revocation, or revision checks.
- **Playback:** The TV's existing `YouTubeWebPlayer` and bundled IFrame HTML are the official video route. Do not replace it with extraction, separate audio streams, or a second player. Advancing time or `PLAYING` status is not proof of visible frames or audible sound; ask for direct human audio confirmation when live playback matters.
- **Data:** Preserve SQLite Songbook/review history, TV queue/current records, and pairing data. Retired Owner PIN data is left untouched on existing installations. Do not uninstall, clear data, or reset guest PINs as a routine fix. Use `adb install -r` for data-preserving emulator updates.
- **Brand/UI:** The original official logo is `mobile_app/assets/branding/K-OKE.png`. Mobile themes are centralized in `mobile_app/lib/koke_theme.dart`; the TV join screen is Compose. Keep QR payloads out of screenshots and reports.

## Current features and source map

| Improvement area | Start here |
| --- | --- |
| Phone Home, floating search, Discover carousel, navigation | `mobile_app/lib/main.dart`, `mobile_app/lib/songbook/live_karaoke_search.dart` |
| YouTube Data API requests and filtering | `mobile_app/lib/songbook/youtube_search_api.dart`, Android identity bridge in `mobile_app/android/app/src/main/kotlin/` |
| Offline Songbook modal, categories, A–Z, pagination, source numbers | `mobile_app/lib/songbook/songbook_modal.dart`, `songbook_section.dart`, `songbook_repository.dart`, `mobile_app/assets/songbook/platinum-p59-v2.json` |
| Phone Connection, WSS state, snapshots and command serialization | `mobile_app/lib/connection_modal.dart`, `mobile_app/lib/feasibility/shared_session.dart` |
| Phone Queue and Remote UI | `mobile_app/lib/remote_screens.dart` |
| Mobile theme, motion, notices | `mobile_app/lib/koke_theme.dart`, `koke_motion.dart`, `koke_ui_tokens.dart` |
| TV join screen, owner UI, player event bridge | `tv_app/app/src/main/java/com/koke/tv/MainActivity.kt` |
| TV V2 listener, QR/PIN invitation, member authentication | `PairingServer.kt`, `V2SessionHub.kt`, `V2JoinAuthority.kt`, `V2SecureServer.kt` in the same TV package |
| TV queue, durable current song, playback revisions | `TvSharedQueue.kt`, `TvSharedPlayback.kt` in the same TV package |
| TV official YouTube player | `YouTubeWebPlayer.kt` and `tv_app/app/src/main/assets/youtube_player.html` |

The Songbook contains **7,637 distinct metadata entries** and **7,646 original printed-number references** extracted from all 78 pages of the owner-supplied Platinum Volume 59 PDF. The owner explicitly authorized catalog distribution as part of K-OKE; the single active JSON asset is included in source and Phone APK. Its catalog is an offline discovery index, not a bundled media library or a list of preapproved YouTube IDs. The PDF, lyrics, audio, and videos are not packaged. See [the import report](76-COMPLETE-PLATINUM-SONGBOOK-IMPORT.md) and [ADR-027](adr/ADR-027-complete-platinum-songbook-index.md).

## Development and verification

Work from the repository root. Check `git status` and preserve existing changes before editing. Use targeted tests for the affected area, then build only the changed application. The current project tree may appear entirely untracked; do not infer that those files are disposable.

| Check | Command or path |
| --- | --- |
| Flutter analysis | `cd mobile_app; flutter analyze` |
| Focused Flutter tests | `cd mobile_app; flutter test test/<affected_test>.dart` |
| Focused TV JVM tests | `cd tv_app; .\gradlew.bat :app:testDebugUnitTest --tests com.koke.tv.<AffectedTest> --quiet` |
| Key-safe phone debug build | `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-mobile-with-youtube.ps1` |
| Key-safe TV debug build | `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-tv-with-youtube.ps1` |
| Phone APK | `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` |
| TV APK | `tv_app/app/build/outputs/apk/debug/app-debug.apk` |

The build scripts read Git-ignored local YouTube API configuration. Never print, paste, log, or commit the keys, and do not bypass the scripts for a release-like test. Confirm `adb devices` and each device's model before installing: emulator serial assignments can change. A TV emulator uses an ADB forward from host `tcp:18766` to TV `tcp:8766`; `tools/keep-v2-emulator-bridge.ps1` restores this development-only bridge. Physical devices use LAN port 8766 and local discovery, not ADB forwarding. See [the connection reliability report](104-V2-CONNECTION-RELIABILITY.md).

## Current acceptance limits

- The latest phone and TV debug APKs were built, installed with `-r`, and reopened on their role-verified emulators. That install check did **not** establish pairing or playback for those exact builds.
- The latest TV join layout was reviewed at 1920×1080 and its QR bitmap path was changed to a bulk write after an initial emulator startup ANR. The QR card was subsequently reduced in size. A fresh phone scan, all D-pad actions, and 1280×720 layout need live verification.
- Physical Xiaomi TV Stick and phone compatibility, including LAN discovery and audio, remains unverified. Android TV emulator audio has been intermittent in prior tests; distinguish emulator output faults from application defects using direct video/audio checks and bounded logs.
- iOS V2 is not implemented/tested. Do not assume Android V2 behavior works on iOS.

For new feature work, check `PROJECT_STATUS.md` for recent evidence, `docs/adr/README.md` for accepted decisions and supersessions, and the specific source/tests above. Record what changed, which tests actually ran, which APK was installed, and what remains unverified. Never describe a build or a playback state as proof of audible karaoke playback.

Update this guide when a later feature changes the runtime architecture, user flow, ownership boundary, build procedure, or verified device support. Keep historical phase reports as evidence rather than silently rewriting them.
