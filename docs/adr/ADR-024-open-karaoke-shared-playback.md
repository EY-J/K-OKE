# ADR-024 — Open karaoke search playback in V2 shared sessions

**Status:** Accepted for Phase 8J.12 (2026-11-23). Supersedes the mandatory manual-approval playback gate in ADR-011, ADR-017 and ADR-020. ADR-020/021 review records and owner-only review authority remain available for optional curation and revocation. ADR-012 search filtering, ADR-019 pinned WSS, and ADR-023 V1/V2 authority separation remain.

## Context

The V2 TV queue accepted only TV-reviewed video IDs, so authenticated phones could search karaoke YouTube results but could not add them until local owner approval. This blocked ordinary search-and-play use. Metadata alone cannot prove karaoke content, and YouTube may still reject embedding.

## Decision

- Authenticated V2 phones may submit a search result's 11-character video ID, title and channel to the TV queue without a review record. The TV validates ID shape, bounded nonempty metadata, karaoke-related terms, obvious non-karaoke title exclusions, capacity, duplicates, command identity, queue revision, and revoked-video records. It never trusts a participant `approved` flag.
- Once admitted, the TV persists the metadata with the queue. The existing atomic handoff selects the first eligible upcoming item, persists current/playback ID/loading and removes that entry exactly once before the official YouTube IFrame driver runs. The TV remains the sole queue and playback authority.
- YouTube's official IFrame player determines actual playback availability. Errors remain visible; an accepted queue/PLAY command is not proof of picture, audio or genuine karaoke content.
- Manual review and owner PIN stay optional curation functions. Existing review and queue data are preserved. Production V2 writes remain behind their existing cutover gate; the explicit debug V2 test gate remains separate.

## Consequences and limits

The TV receives title/channel from an authenticated participant and screens them conservatively; it does **not** independently prove that metadata came from a YouTube search or that the video is genuine karaoke. A malicious authenticated participant could mislabel an ID. This is a known trust limit of open search playback and requires a separate TV-side metadata/provenance design if stronger enforcement is later required. Region, embed, network and audio failures remain possible. No media is downloaded or extracted. The V1 single-phone path and TV review registry are retained.
