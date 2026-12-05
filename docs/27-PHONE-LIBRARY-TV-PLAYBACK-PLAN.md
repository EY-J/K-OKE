# 27 — Phase 2A phone library and TV playback plan

**Date:** 2026-11-17 (Asia/Shanghai). **Status:** Architecture accepted in [ADR-009](adr/ADR-009-phone-library-tv-playback.md); audit and plan only. No app code, schema migration, protocol version, song download, or device test was changed by this document. Earlier [Phase 1B evidence](23-PHASE-1B-SOURCE-VALIDATION.md) remains the most recent runtime evidence. Phase 1C documentation and a physical-device inventory were not found in this checkout.

## Existing code audit

| Area | Present and reusable | Gap for Phase 2A |
| --- | --- | --- |
| Phone UI | `mobile_app/lib/main.dart`: QR image/camera flow, connected status, Play/Pause/seek controls, placeholder songbook/favorites/recent. | Real library, queue, current/next, download and cache UI. |
| Paired control | `mobile_app/lib/feasibility/connection.dart`: offer validation, authenticated prototype WebSocket session, heartbeat/resume, command ID/ack, playback status, `media.ready`. | Queue authority, revisioned snapshots, selected-asset grants, lyric delivery, production identity/security. |
| Phone HTTP host | `mobile_app/lib/feasibility/media_host.dart`: original 30 s WAV fixture, bearer-gated GET/HEAD, full 200, single-range 206, unsatisfiable 416, ETag, length/type and expiry. | Opaque asset-to-private-file lookup, immutable/versioned asset identity, grant scope/renewal, concurrency, interrupted-read recovery, file-change handling, Android service. It currently uses temporary storage and a Flutter-process server, not a persistent song library. |
| Android native | `mobile_app/android/app/src/main/kotlin/com/koke/mobile/MainActivity.kt` is the Flutter bridge; manifest has INTERNET/CAMERA. | Foreground hosting service and lifecycle bridge; verify service type and runtime prerequisites before adding permissions. |
| TV playback/UI | `tv_app/app/src/main/java/com/koke/tv/MainActivity.kt`: Compose QR/status/player and Media3 ExoPlayer with Play/Pause/seek, duration and error status for phone tone and Commons proofs. | Selected-song UI, current/next and singer/number, synchronized lyrics, queue snapshot handling; avoid replacing current player route. |
| TV control | `tv_app/app/src/main/java/com/koke/tv/PairingServer.kt`: one-use QR nonce, in-memory session, heartbeat/resume, bounded command deduplication, tone media offer. | New versioned queue/lyric messages and reconnect reconciliation; TV must become a queue mirror. |
| Commons | `CommonsKaraokeSource.kt` and `CommonsRangeDataSource.kt` retain individually reviewed direct-source experiments. | HTTP 429 blocks end-to-end proof; keep optional and do not use as baseline phone-download source. |
| Shared contract | `shared/PROTOCOL-DRAFT.md` documents implemented subset and older unimplemented TV-owned queue examples. | Revise the proposal and contract tests when implementation begins; do not treat old examples as wire behavior. |
| Persistence | No SQLite/Room/Flutter DB implementation or migrations found; `pubspec.yaml` has no database or file-library packages. | Choose one small maintained Flutter SQLite binding at implementation time; create migrations, indexes and repositories. |

**Build configuration inspected:** the mobile Android module compiles against SDK 37, takes its min/target SDK and NDK version from Flutter, and targets Java 17; the TV module compiles against SDK 37, targets SDK 36 with min SDK 23, Java 17, Compose, Media3 ExoPlayer 1.11.1, Java-WebSocket 1.6.0 and ZXing 3.5.4. Both manifests currently allow cleartext for the prototype; the phone manifest has no foreground service. No Gradle or dependency change is needed for this audit.

The existing Android phone and TV debug builds, Flutter analysis/tests, and emulator tone regression **passed in the Phase 1B run**. They were not rerun for this documentation-only audit. Actual speaker output, physical TV, Android locked/background hosting, and iOS host lifecycle remain unverified. No new dependency is proposed for this planning change.

## Authority and data flow

```mermaid
flowchart LR
  P[Phone Flutter UI] --> D[(Phone SQLite metadata and queue)]
  P --> F[(Phone private authorized files)]
  D --> H[Phone authenticated HTTP host]
  F --> H
  P <-->|paired WebSocket control, queue snapshots, status| T[TV Compose UI and Media3]
  T -->|scoped GET/HEAD and byte ranges| H
  T --> B[Volatile player buffers and lyric cues]
  O[Permitted original source/player] -.->|only after route review| T
```

The **phone** decides catalog identity, rights, file availability, queue order/current/next, singer assignment, downloads, and cache eviction. The **TV** measures playback position/duration/state and renders the current snapshot; it can request Play/Pause/seek and report end/error, but does not reorder the queue independently. A local TV remote action is sent back as an intent to the phone when it changes queue state. On reconnect the phone sends a complete revisioned snapshot; TV discards stale revisions and resumes only an asset whose grant and file identity are still valid. Keep one host phone initially.

## Media routes and phone HTTP design

**Downloaded, authorized file:** preserve the `/v1/assets/<opaque-id>` shape and `Authorization: Bearer` header. Resolve the ID in the phone database to a canonical file inside an app-owned directory; never accept a path from the TV or expose a private path in JSON. A grant binds session, TV identity, asset ID/version and expiry; revoke on unpair, file removal or rights change. Match ETag to immutable content hash/version; if a file changes mid-stream, return an explicit conflict/error and require a new offer. Do not log grants or paths. Keep the server user-visible and stop it on disconnect/stop hosting.

Serve GET/HEAD with stable MIME, length, ETag and `Accept-Ranges: bytes`; GET without Range returns 200, a satisfiable single range returns 206 with correct `Content-Range` and body length, and an unsatisfiable range returns 416 with `Content-Range: bytes */<size>`. Handle If-Range and mismatched versions explicitly when added; reject multiple ranges if unsupported, never silently send a wrong slice. Bound concurrent reads, timeouts and chunk sizes; cancel stalled transfers, and let Media3 re-request after interruption. The existing range parser is a starting point; test against [RFC 9110](https://www.rfc-editor.org/rfc/rfc9110.html#section-14), including HEAD, suffix and end-of-file cases.

**Undownloaded file:** evaluate direct TV access only when source terms allow the TV player and the file actually prepares and sounds audible. A provider-compliant phone relay is a separate capability and rights review; do not proxy by default. A source requiring its official player must use it. A Commons license on one file says nothing about another, and the observed 429 remains a blocker for the two current proofs. The 2 GB target does not authorize bulk acquisition.

Android hosting needs a user-started, visible foreground service with a defensible type and current manifest/runtime prerequisites; Android lists `connectedDevice` for network interactions and local-device transfer as a possible use case ([service types](https://developer.android.com/develop/background-work/services/fgs/service-types), [transfer guidance](https://developer.android.com/develop/background-work/background-tasks/data-transfer-options)). Confirm on target API levels before implementation. Keep the server alive when Flutter UI backgrounds only after lifecycle tests. iOS apps are normally suspended in background and background modes are limited; sustained HTTP serving is **not established** ([Apple background modes](https://developer.apple.com/documentation/xcode/configuring-background-execution-modes)). Treat iOS as foreground-only until physical tests prove a compliant path; do not misuse audio background mode to keep a file server alive.

## Proposed phone SQLite schema (no migration yet)

| Table | Key fields and constraints | Purpose |
| --- | --- | --- |
| `song` | `id` PK, optional unique `song_number`, title/artist, normalized search fields, category/language | Stable metadata; title alone never proves media identity. |
| `source_item` | `id` PK, `song_id` FK, provider/source ID unique together, source page, karaoke kind, review/availability timestamps | Discovery and provenance; a candidate is not playable by default. |
| `asset` | `id` PK, `song_id` FK, source FK nullable, kind/format/MIME, private relative key, size/hash, duration, availability, storage class | One physical version; no media BLOB or absolute path sent to TV. |
| `asset_rights` | asset FK, source/license/permission scope, download/hosting/derivative flags, attribution, reviewed_at | Per-item rights gate; uncertain permission blocks download or hosting. |
| `lyric_track` / `lyric_cue` | track ID, asset FK, format, hash, offset, rights; cue sequence/start/end/text | Lyrics bind to exact asset version; no unauthorized text. |
| `queue_entry` | ID, session ID, order, song/asset/singer, state; session revision | Phone owns order/current/next; transaction and monotonically increasing revision. |
| `favorite` / `recent_play` | song FK, unique favorite; played_at and outcome | User state; favorite also protects a downloaded asset from auto-eviction. |
| `download_job` | ID, asset/source, state, bytes, expected hash, error/retry; only permitted routes | Resume/verify explicitly; no generic provider downloader. |
| `file_inventory` | asset FK, storage class (`managed_cache` or `permanent`), bytes, last access, pinned, verified hash | Eviction/accounting; enforce physical file existence on open. |

Use foreign keys, transactions, unique source IDs, indexes on normalized search and queue order, explicit schema migrations, and a reconciler for missing files. Keep rights history rather than overwriting it silently. `cache limit` is a local setting, default target 2 GB, not a database of song bytes. Resolve the exact Flutter SQLite library and migration tool when implementation is approved; do not add packages yet.

## Lyrics and queue contract proposal

The first slice uses an **original short test song and original timed text** with explicit provenance. The existing tone is insufficient as a lyric/song proof. No such song asset or cue file was found in the repo, so acquisition/creation and rights recording are an implementation prerequisite. A small generated musical fixture with authored lyrics can avoid third-party licensing and Commons throttling; record its composition, recording and text ownership before use. Do not bundle a large media library.

Normalize validated lyric input to ordered millisecond cues tied to `asset_id` + content hash and optional offset. LRC is a lightweight timestamped-line candidate; validate encoding, repeated timestamps, offset and missing end times. [UltraStar TXT](https://github.com/UltraStar-Deluxe/format/blob/main/The%20UltraStar%20File%20Format%20%28v2%29.md) has BPM/beat note timing and `#GAP` in milliseconds, so conversion needs version-aware timing and matching audio. [MIDI lyric meta events](https://midi.org/smf-lyric-meta-event-definition) / KAR can carry karaoke text but MIDI playback also needs a suitable synthesizer/soundfont and tempo-event clock; Media3 file support alone does not establish this. The first slice supports only authored timed text; UltraStar, LRC import and MIDI/KAR remain separate compatibility gates. Render cues from TV `player.currentPosition`, including pause, seek both directions, buffering and end; do not advance lyrics with an independent wall clock. Bound cue payload size and never ship a whole unlicensed lyric corpus.

Extend the existing authenticated protocol **after** writing a versioned contract. Suggested messages: phone `queue.snapshot {session_id, revision, current, next, entries?}` and `queue.changed {revision, operation, entry}`; TV `queue.snapshot.request {known_revision}`; phone `lyrics.cues {asset_id, asset_hash, revision, start_ms, cues}` in bounded pages or a scoped local endpoint; existing `media.ready` gains selected asset version and grant. Include opaque song/asset IDs, song/singer numbers, names, lyric-track ID, command/event IDs, and explicit rejection codes. Acks are not proof that playback completed. The TV reports measured status/errors and current queue-entry ID; the phone advances/reconciles the queue transactionally on ended/error events. Establish ordering, idempotence, stale-revision rejection, maximum message size (current TV cap 8 KiB), reconnect snapshot, grant renewal and compatibility/version negotiation before coding. Old TV-authoritative queue examples in `shared/PROTOCOL-DRAFT.md` are historical proposals, not existing behavior.

## Storage, cache and security

Keep authorized media in phone-private app storage, outside SQLite and APK. Distinguish `permanent` downloads from an app-managed `managed_cache` directory. Android's OS `cacheDir` can be cleared under low storage, so a 2 GB managed target should use app-private file storage with explicit eviction, free-space checks and a user clear control; this is an implementation choice to validate against actual phone capacity ([Android app-specific storage](https://developer.android.com/training/data-storage/app-specific)). Reserve safety headroom, never preallocate 2 GB, and cap a download before starting. Stage as `.part`, verify size/hash and rights/version, then atomically publish; clean failed stages. LRU-evict only unpinned, non-favorite, inactive managed files; never evict current/next or an open stream. A favorite protects its downloaded assets from automatic deletion but does not trigger a download. Reconcile DB and filesystem after restart. TV stores only player buffers and bounded in-memory cues/metadata; test for leftover app files after playback and restart.

The existing QR proof uses plaintext WebSocket/HTTP, a bearer grant on a shared LAN, process-memory TV identity, and no Android foreground host ([security status](10-SECURITY-AND-PRIVACY.md)). Pairing alone is not confidentiality. Before serving a user file beyond controlled prototypes, design verified identity or secure transport, short-lived scoped/rotated grants, revocation, rate/concurrency limits, path-traversal rejection, and secret-safe logging. Test unauthorized GET/HEAD, guessed IDs, token reuse across assets/sessions, stale grants, and LAN interception assumptions. Do not claim the current prototype is production secure.

## Incremental implementation and approval gates

1. **First approved task:** create one small original, rights-recorded test song plus original timed cues; define a minimal versioned selected-asset/queue snapshot contract and tests. Keep the existing tone path unchanged. If a suitable fixture cannot be made or licensed, mark this gate blocked.
2. Add a phone private-file inventory and minimal SQLite migration for one song/asset/rights/lyric/queue entry. Extend the HTTP host to serve that one file with scoped range grants; verify GET/HEAD/200/206/416, file replacement, and interrupted transfer. No catalog or download manager yet.
3. Add phone queue authority and TV current/next/singer/number mirror. Reuse WebSocket pairing/resume; test revision/dedup/reconnect and existing controls.
4. Add TV timed-text renderer against Media3 clock and selected-song Play/Pause/forward/back seek; verify audible output and cue timing manually. Check no permanent TV song file remains.
5. Only after the vertical slice passes, add Android foreground host lifecycle, source-specific permitted download job, managed cache, permanent/pin/favorite policy, then broader catalog/search. Evaluate iOS separately; MIDI/KAR and other lyric imports get independent proofs.

**First vertical-slice exit evidence:** legal provenance; phone-private song file; authenticated LAN 200/206 and actual Media3 preparation; human-confirmed audible TV output; phone Play/Pause; both seek directions with correct cues; current/next metadata; post-play TV storage inspection; unchanged tone/Commons availability. Emulator and physical results must be separated. This plan does not claim that gate has passed.

## Testing matrix and open risks

| Test | Required evidence | Current result |
| --- | --- | --- |
| Existing pairing, tone, controls, HTTP range, reconnect | Re-run both builds, Flutter analysis/tests and emulator end-to-end after each protocol change | Prior Phase 1B PASS; not rerun in this audit |
| New file server and grant | HEAD/GET/206/416, length/range/ETag, unauthorized/revoked/cross-asset access, interrupted reads | NOT TESTED |
| New song and lyrics | Rights/provenance, audible output, duration, pause, seek both ways, cue drift/timing with human review | NOT TESTED; fixture absent |
| Queue and restart | Revision, dedup, current/next/singer/number, reconnect, process restart, no TV library files | NOT TESTED |
| Phone storage/cache | Low space, 2 GB configuration, LRU, active/pin/favorite protection, `.part` cleanup | NOT TESTED; available storage unknown |
| Android lifecycle | Foreground/background/locked screen, service stop, Wi-Fi loss/rejoin on physical phone | BLOCKED on device/service implementation |
| iOS lifecycle | Foreground serving/control and background suspension on physical iPhone | BLOCKED on device/platform proof |
| Physical TV | Codec, D-pad, actual speaker output, seeking, temporary buffers, no persistent media | BLOCKED on device access |

Open questions: exact phone/TV models and free space; permitted download/relay source(s); original fixture creation; production LAN security bootstrap; Android foreground-service policy on supported API levels; iOS hosting fallback; MIDI synthesizer/soundfont rights and device performance; acceptable lyric drift and cue payload size. The next development step is **gate 1 only**, after approval. No full catalog, mass download, queue UI suite, or paid integration is authorized by this plan.
