# Phase 8I — V1 to V2 authority migration

**Status (2026-11-21): gated migration foundation implemented; production cutover BLOCKED.** V1 remains the active phone-owned queue and playback path. The V2 TV queue and playback foundations are still read-only in production. No application data was cleared or APK installed.

## Authority and storage

The TV now has a one-way `TvSessionAuthority` latch. With no activation marker, V1 may mutate state. After a future, explicit TV-local owner cutover, a Keystore-protected atomic marker would make V2 the only mutation authority. A corrupt marker or missing marker with a surviving activation key blocks **both** paths; a restart cannot silently fall back to V1. Activation requires all readiness gates: owner authorization, pinned WSS, TV API key, independently eligible video, and V1 controller disconnection. No production code invokes activation yet.

The V1 server rejects its media, playback, YouTube load and phone snapshot mutations when V2 authority is active. The V2 hub checks the authority latch in addition to its still-disabled production queue/playback flags. Existing V1 pairing, reconnection and heartbeat paths remain. TV queue files are now scoped to the owner-opened V2 session ID; the old single-file queue is read only if its embedded session ID matches. Old session files and phone SQLite records remain untouched. A newly opened V2 session gets its own queue/playback foundation.

The existing V2 foundations already serialize queue mutations, use queue revisions and command IDs, reject unapproved IDs through the TV registry, broadcast snapshots, and reject duplicate/stale playback commands. These are tested with injected test-only write gates. They do **not** yet constitute live TV-authoritative playback: the V2 playback state machine is not wired to the official IFrame player, natural completion is not wired to TV-owned Next, current playback is memory-only, and queue dequeue and playback state change are not one atomic recovery transaction. The phone V2 client remains a read-only snapshot cache and does not route search/remote actions to V2. Thus the TV cannot yet be the sole live playback authority.

## Eligibility and cutover blockers

The TV-local owner PIN is enrolled on the emulator and pinned WSS with QR + shared PIN joining was previously verified for one phone. At this check, neither `tv_app/.env.youtube-tv.txt` nor `YOUTUBE_TV_API_KEY` was configured. No live TV-side YouTube availability check or TV-owned approval has been completed. Phone-side approvals and its API key cannot substitute. TV registry eligibility therefore fails closed, and both production V2 mutation flags remain false.

**Owner action:** create a separate Android-restricted YouTube Data API v3 key for `com.koke.tv` and the debug signing SHA-1 documented in [TV key setup](54-TV-OWNER-ENROLLMENT-AND-API-KEY-SETUP.md). Save only the key in Git-ignored `tv_app/.env.youtube-tv.txt`, then use `tools/build-tv-with-youtube.ps1`. Do not paste the key into chat. After a configured TV build, the owner must inspect and explicitly approve at least one video on the TV. Engineering must then connect V2 phone controls and TV IFrame/terminal events, persist and reconcile current playback, implement a TV-local cutover action, and validate multi-phone synchronization before opening the production flags. Supplying the key alone does not enable V2 writes.

## Focused verification

| Check | Result |
| --- | --- |
| Missing prerequisites keep V1 as sole authority; activated marker survives reload; corrupt/unwritable marker blocks writes | PASS — 3 JVM `TvSessionAuthorityTest` cases with in-memory persistence |
| V2 queue/playback writes rejected even with test feature flags when authority latch denies them | PASS — 1 `V2SessionHubSocketTest` case |
| Two authenticated participants receive the same committed queue update and shared playback snapshots reconnect | PASS — 2 selected hub socket cases with test-only gates |
| Queue revisions, concurrent adds, duplicate/unverified IDs, remove/reorder/clear, store recreation and failed write | PASS — 5 `TvSharedQueueTest` cases with in-memory persistence |
| Explicit playback controls, duplicate Next and stale target/revision | PASS — 3 `TvSharedPlaybackTest` cases with in-memory persistence |
| Owner-opened session, member credential invalidation and authority recreation | PASS — 3 `V2JoinAuthorityTest` cases with in-memory persistence |
| TV debug build | PASS — `:app:assembleDebug`; keyless build only |
| Android Keystore authority marker, TV process restart and actual V1/V2 cutover | NOT TESTED — cutover disabled; JVM tests use in-memory store |
| Two live phones, natural IFrame completion and TV-owned audio | NOT TESTED — production V2 writes closed |
| Configured TV Data API, live TV approval and eligibility refresh | BLOCKED — no TV key configured |

The selected 17 tests reported zero failures or errors. The TV build was rerun after the final server edit. Mobile source did not change, so no mobile build or full Flutter suite was run. Existing Phase 8H.2 emulator joining evidence remains historical evidence, not a new Phase 8I session test.

## Exact files changed

- Created `tv_app/app/src/main/java/com/koke/tv/TvSessionAuthority.kt` and `tv_app/app/src/test/java/com/koke/tv/TvSessionAuthorityTest.kt`.
- Modified `tv_app/app/src/main/java/com/koke/tv/PairingServer.kt`, `V2SessionHub.kt`, `TvSharedQueue.kt`, and `tv_app/app/src/test/java/com/koke/tv/V2SessionHubSocketTest.kt`.
- Created this report and [ADR-023](adr/ADR-023-one-way-v1-v2-authority-latch.md); updated `docs/adr/README.md`, `docs/04-DATABASE-DESIGN.md`, `docs/05-API-AND-COMMUNICATION.md`, `PROJECT_STATUS.md`, and `CHANGELOG.md`.

**Production readiness: NO.** Retain V1 and the closed V2 mutation gates until the eligibility, playback, phone routing and recovery work above is complete and tested.
