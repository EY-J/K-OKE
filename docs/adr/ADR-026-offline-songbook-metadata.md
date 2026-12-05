# ADR-026 — Offline source-index songbook beside V2 search

**Status:** Partially superseded by ADR-027 (2026-11-23): the OPM/International-only public filter and regional exclusions no longer apply. Source-index separation from YouTube playback and V2 queue remains accepted.

## Context

The phone currently offers direct YouTube karaoke search and a TV-authoritative V2 shared queue. The owner supplied the 78-page Platinum Karaoke Volume 59 P-Series index and wants offline numbered browsing. The source number is an index reference, not a YouTube video ID. The old phone `song` table has unrelated permanent K-OKE numbers and editorial approvals, so importing Platinum numbers into it would conflate distinct identities and policies.

## Decision

- Store versioned source-index metadata in a separate `songbook_entry` table in the existing phone SQLite database. Preserve all previous tables, approvals and migrations. The public repository filters to classified OPM and International entries. Ambiguous and explicitly excluded regional-language rows remain private audit records.
- Generate the metadata asset from the supplied PDF with a reproducible, column-aware extractor. Preserve source spelling, leading-zero source numbers, page and volume. Give each row a deterministic internal ID independent of its karaoke number. Do not package the PDF, audio, lyrics or YouTube media.
- A songbook selection populates the existing karaoke-only YouTube search with title and artist. The user chooses a candidate; the existing authenticated V2 `QUEUE_ADD` path remains the only queue writer. No source number, candidate, or PDF row is automatically playable or approved.
- Preserve direct YouTube search as a separate discovery path. Owner review/revocation and TV playback policy remain unchanged.

## Consequences

Browsing works offline after the metadata asset is imported into SQLite. YouTube search and playback still require network access, a configured key, a V2 session and an eligible result. Classification is conservative; entries without adequate evidence require later review and do not appear publicly. A versioned asset update replaces only songbook rows transactionally and never modifies TV session or historical catalog records.
