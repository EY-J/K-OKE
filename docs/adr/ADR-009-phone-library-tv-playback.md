# ADR-009 — Phone-managed library and TV-only playback

**Status:** Partly superseded (2026-11-18) by [ADR-011](ADR-011-karaoke-only-catalog.md) for public song eligibility and the phone-owned song-file primary route. [ADR-015](ADR-015-tv-coordinated-multi-device-session.md) supersedes phone queue/session authority **for a future version 2 shared session only**; the implemented version 1 phone-owned queue remains accepted until explicit cutover. Phone catalog/review authority, TV-only playback/display, and existing paired feasibility routes remain. Originally accepted 2026-11-17 by the Phase 2A product direction. Superseded [ADR-008](ADR-008-online-first-karaoke-providers.md) where it made online-hosted media the primary route, limited phone hosting to a tone fixture, or assigned queue authority to the TV. [ADR-003](ADR-003-local-first.md) and [ADR-004](ADR-004-phone-media-storage.md) remain historical. [ADR-005](ADR-005-http-websocket.md), [ADR-006](ADR-006-sqlite-catalog.md), and [ADR-007](ADR-007-media3-playback.md) remain relevant subject to later decisions.

**Phase 8J.14 supersession:** [ADR-025](ADR-025-v2-only-session-and-v1-retirement.md) retires the V1 phone-owned queue and pairing runtime. Historical phone SQLite records remain, and TV-only playback/display remains.

## Context

The accepted online-provider architecture has not produced a reliable playable source: the two individually reviewed Commons files encountered HTTP 429 during TV Media3 preparation ([Phase 1B evidence](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/23-PHASE-1B-SOURCE-VALIDATION.md)). The approved Phase 2A direction makes the phone the library, download, lyric, and queue authority; the TV is a playback and display device. This is a product decision, not evidence that any third-party track may be downloaded, relayed, or redistributed. The Phase 0.5C phone-hosted generated tone and paired Media3 route are reusable, while production storage, background hosting, and physical devices remain unverified.

## Decision

- The phone owns the SQLite catalog, rights/provenance and verification records, authorized audio and MIDI/KAR files, lyric data, favorites/history, download jobs, cache policy, and authoritative queue. The initial **automatic managed-cache target is 2 GB and configurable**; it is a ceiling subject to free-space and device testing, not a preallocation or a promise of capacity. Optional permanent downloads are separate and never automatically evicted. Pinned and favorite items are protected from automatic deletion.
- The TV receives only the selected asset's opaque identity, a scoped temporary media endpoint/grant, current and next song metadata, bounded lyric cues, and queue revisions. It plays authorized supported media with Media3 or a separately validated MIDI synthesizer, renders lyrics against its player clock, and reports playback state. It keeps no permanent song library, catalog mirror, or downloaded song files; ordinary player buffers are allowed.
- For a **downloaded and authorized** song, the phone serves bytes from private application storage over the paired LAN session. Retain the Phase 0.5C authenticated WebSocket and HTTP range approach; evolve it with per-asset grants, revocation, file identity, and lifecycle controls. The phone remains authoritative for queue changes, while the TV remains authoritative for measured playback position/state.
- Online discovery is still useful, but finding a song does not authorize download, relay, caching, or TV playback. Each provider must explicitly permit the selected route. When a song is not downloaded, use its authorized original player or direct source only if verified on TV; a phone relay requires separate provider permission. Keep karaoke-first filtering and free-resource priorities from ADR-008. No paid APIs, subscriptions, unauthorized extraction, bulk downloads, or unlicensed assets.
- Preserve existing QR pairing, test-tone hosting/playback, Commons proof, and phone remote controls while extending the contract. Production transport security, foreground hosting, iOS behavior, format support, and lyrics synchronization require separate gates.

## Alternatives considered

Continue online-only playback: no viable source has passed end-to-end preparation here, and it does not meet the newly approved phone library ownership. Revert wholesale to ADR-003/004: those records contain TV catalog/cache and queue assumptions that conflict with the new TV-only scope. Put the library on the TV: its capacity is unknown and the product explicitly assigns primary storage to the phone. Relay every online source: provider terms and rights vary, so a blanket relay is unacceptable.

## Advantages

The verified paired LAN range and Media3 path can be extended; TV storage stays small; a phone can manage provenance, cache, lyrics, and queue in one place. Authorized local assets can remain playable without dependence on a throttled source during the session, subject to phone-host availability.

## Disadvantages and risks

Phone storage, battery, Wi-Fi, foreground-service policy, and iOS suspension become critical. A 2 GB target may be too large for a particular phone. Media availability and legal download rights remain per item. MIDI/KAR needs a separate soundfont/synth and timing proof. The current plaintext prototype does not provide LAN confidentiality or strong TV identity.

## Consequences

Implement in vertical slices only after the [Phase 2A audit and plan](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/27-PHONE-LIBRARY-TV-PLAYBACK-PLAN.md). Update the phone schema and protocol specification before their implementations; version queue messages and design reconnect reconciliation. Prove an original or individually authorized small test song with timed cues, audible TV output, forward/back seek, current/next display, and no TV file persistence before expanding the catalog or download manager. Record Android and iOS lifecycle results separately. Prior ADRs and Commons evidence remain available for history and optional future provider routes.
