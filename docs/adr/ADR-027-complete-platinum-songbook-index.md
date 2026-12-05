# ADR-027 — Complete Platinum source-index catalog

**Status:** Accepted for Phase 9.1 (2026-11-23). Supersedes ADR-026's public OPM/International-only filter and its exclusion of regional and uncertain entries. ADR-026's separation of source metadata from playable YouTube media remains in force.

## Context

The 78-page owner-supplied Platinum Volume 59 PDF contains 7,646 printed song rows, while Phase 9 exposed only 1,552. The owner requested every distinct entry, including regional and uncertain classifications, in the offline Songbook.

## Decision

- Import all numbered PDF rows into a versioned, metadata-only phone asset. Consolidate conservatively by normalized title **and** nonempty artist; retain every printed number, spelling, page and column as a source reference. Rows without an artist remain separate because identity cannot be established safely.
- SQLite schema 11 adds `songbook_song` and `songbook_reference`. It leaves schema-10 songbook rows and historical catalog/approval records intact. The Songbook reads the new tables and searches all source numbers.
- Expose OPM, International, Visayan, Ilocano and Needs review, plus an All view. Classification uncertainty is visible. A source row is a discovery prompt only: selecting it still opens the existing karaoke-focused YouTube search. It never becomes a queued or approved video automatically.
- Do not bundle the PDF, lyrics, audio or YouTube media. Keep V2 queue, authentication and playback unchanged.

## Consequences

Offline browse expands to the complete distinct index. The source has missing artists and no reliable language label for most rows; these remain visible under Needs review. Normalization can consolidate textually identical entries that might denote different recordings not distinguished in the PDF. Source references preserve the evidence for later correction. APK installation and live browsing are separate acceptance steps.
