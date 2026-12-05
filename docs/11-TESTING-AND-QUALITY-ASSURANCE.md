# 11 — Testing and quality assurance

**Status:** Test plan plus Phase 0.5C emulator evidence. Both Android debug APKs built, Flutter analysis and five tests passed, and the TV/phone emulator workflow demonstrated QR image decode, pairing, acknowledged playback commands, authenticated HTTP media, `206` range seeking, disconnect, and controlled socket recovery. The live camera path, real Wi-Fi outages, physical-device codec/audio behavior, Android background hosting, and iOS remain unverified. Results and screenshots are in [emulator integration](20-EMULATOR-INTEGRATION-FEASIBILITY.md); earlier starter evidence remains in [application foundation](19-APPLICATION-FOUNDATION.md).

The online-first [Commons Media3 proof](22-COMMONS-MEDIA3-PROOF.md) adds provider-specific checks: exact karaoke/rights review, metadata-to-URL resolution, direct source HTTP `200`/`206`/`429`, Media3 preparation, measured duration, audible sound, play/pause/seek, error display, and physical TV compatibility. A successful HTTP response or `isPlaying` state is not evidence of audible playback. The new TV build and unchanged mobile analysis/tests/build pass; Commons playback remains blocked by a source `429` until a valid bounded transfer is observed.

[Phase 1B](23-PHASE-1B-SOURCE-VALIDATION.md) tested a second CC0 instrumental: HEAD and initial bounded ranges passed, but Media3 received 429 on a later range. The same run passed emulator QR pairing and generated-tone Play/Pause/seek regression. Audible Commons playback and physical-device compatibility remain blocked or untested as recorded in that report.

[Phase 2A](27-PHONE-LIBRARY-TV-PLAYBACK-PLAN.md#testing-matrix-and-open-risks) adds planned gates for an original or individually authorized phone-stored song, file identity and scoped HTTP grants, phone-owned queue revisions, lyric timing against Media3, no permanent TV files, cache/pin/favorite safety, and Android/iOS lifecycle tests. None of these new gates has been run. Preserve the existing tone and Commons regression paths.

| Area | Evidence required |
| --- | --- |
| Catalog | 3,000 metadata entries searchable by title, artist, number, category; duplicate and migration checks. |
| Pairing/transport | QR, discovery/manual fallback, expired tokens, unpair, reconnect, duplicate/out-of-order commands, isolated Wi-Fi. |
| HTTP streaming | `HEAD`, full `GET`, start/middle/end/suffix ranges, `206`/`416`, interrupted and changed files, seeking. |
| Media | Real stick codec matrix by container, video/audio codec/profile/resolution, full playback, seek, pause, buffer, cache eviction. |
| Lyrics | Human review checklist plus automated cue integrity, wrong version, drift after seek/pause, CDG render/timing. |
| Mobile lifecycle | Android foreground hosting with screen locked; iOS foreground and background transitions separately. |
| UI/accessibility | TV D-pad focus and readability; Android/iOS screen readers, text size, contrast, failure messages. |
| Security | Unauthorized LAN clients, replay, guessed URLs, path traversal, token expiry/revocation, log inspection. |

Use small rights-cleared fixtures and record their provenance. The exact device model, OS/build, app build, file checksum, network setup, result, and known limitations accompany test evidence. Emulator tests can help development but cannot validate hardware decoder, HDMI, TV remote, or background-host behavior. A feature is marked **implemented** only when code exists; **verified** requires passing relevant evidence on target platforms. Failures remain documented rather than being described as broadly supported.

The Phase 1 gate in [roadmap](13-ROADMAP-AND-MILESTONES.md) must pass before expanding the catalog or building all screens.
