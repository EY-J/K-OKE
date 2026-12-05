# ADR-013 — Search-only phone remote

**Status:** Accepted for Phase 5 (2026-11-20). Supersedes the public numbered-song and browsable-catalog direction retained in [ADR-011](ADR-011-karaoke-only-catalog.md). [ADR-012](ADR-012-direct-filtered-youtube-search.md) remains the live karaoke search and eligibility policy; [ADR-010](ADR-010-official-youtube-iframe-tv.md) remains the TV playback route.

## Context

The product is now a search-only karaoke application. Users search ordinary song titles or artists on the phone and use it as the remote. The TV displays the selected video. Phase 4.1 retains historical approved-song records, permanent numbers, and review events in SQLite, but public browsing or numbering is no longer part of the product.

## Decision

- The phone presents search results, current playback, upcoming queue, and remote controls. It does not present a traditional songbook, permanent song numbers, categories, or curated suggestions.
- Existing approved rows and verification history remain stored and may appear as matching search results without exposing their permanent numbers. No new numbered catalog workflow is added in Phase 5.
- Live YouTube results still pass ADR-012's strict automatic gate and remain labeled as automatically filtered. Neither search metadata nor this ADR claims human verification.
- The TV keeps the official IFrame player and authenticated WebSocket session. The phone owns the queue and sends current-song remote commands with a playback ID; the TV rejects a command targeting an older video. Protocol version remains 1.

## Alternatives and consequences

Deleting the historical catalog would remove approval evidence and risk existing data. Keeping a browsable numbered songbook would conflict with the current product direction. The search-only surface keeps the review data internally while deferring any future songbook to a separate decision. Physical TV compatibility and volume behavior still require device evidence.
