# 13 — Roadmap and milestones

**Status:** [ADR-012](adr/ADR-012-direct-filtered-youtube-search.md) governs the current direct public search. The phone retains approved song `0001`, its SQLite review history, and a separate automatically filtered live-result path. Live Data API search and filtered-result playback await a locally configured key and real playback review; physical TV compatibility is open. The earlier Phase 2A phone-file and TV-queue sequences below are historical; no dates are promised.

## Superseded online-first Phase 1 order (historical)

1. Prove at least one individually reviewed, free, permitted online karaoke source on the TV; record HTTP behavior, Media3 preparation, audible playback, seek, duration, errors, attribution, and physical-device evidence. The [Commons proof](22-COMMONS-MEDIA3-PROOF.md) is this first gate.
2. Define independent provider discovery, karaoke verification, playback authorization, playback, and lyrics capabilities. Preserve the Phase 0.5C paired tone fixture.
3. Add a metadata-only SQLite schema and provider-scoped caches after source rules are known. Then implement reviewed karaoke search and categories.
4. Add the TV-owned queue, lyric timing where permitted, favorites, and recent plays with source-specific tests.

Do not use paid APIs or subscriptions, bulk-download songs, or treat generic music search hits as karaoke. Physical-device and source availability remain separate gates.

## Earlier roadmap (historical)

## Phase 0 — Foundation (documented)

Create the charter, requirements, architecture, data/protocol plans, ADRs, repository layout, risk register, and completeness report. This phase contains no app implementation. See [completeness report](15-PHASE-0-COMPLETENESS.md).

## Phase 1 — Feasibility and contracts (recommended next)

1. Identify the exact Xiaomi stick model, Android version, free storage, memory, decoder profiles, and TV/remote behavior.
2. Install toolchains and scaffold minimal Flutter Android/iOS and Kotlin TV projects.
3. Prove QR/manual pairing, authenticated command round trip, Android foreground host, HTTP range/seek on a rights-cleared fixture, and failure/reconnect behavior on real hardware.
4. Test representative MP4, MP3, MKV, and MP3+CDG files; implement only the smallest CDG rendering proof needed to assess feasibility.
5. Test iPhone foreground control and hosting; measure background suspension and select a documented fallback if continuous hosting fails.
6. Freeze v1 protocol/schema and record device support matrix, security decision, and any superseding ADRs.

**Exit gate:** repeatable physical-device demo and test report; unresolved platform constraints have explicit product fallback. Do not claim generic format support from one file.

## Phase 2 — Core personal-use session

Build import/provenance, SQLite catalog, search, QR pairing, verified-song workflow, queue/singers, TV player/lyrics, cache, and recovery. Android phone hosting is first. Require end-to-end tests and human verification of fixtures.

## Phase 3 — Cross-platform quality

Complete iOS control/storage experience within validated lifecycle limits, favorites/recent, accessibility, UX polish, performance at 3,000 metadata entries, and broader device/codec tests. Public distribution or media licensing is a separate decision.
