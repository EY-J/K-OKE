# ADR-011 — Permanent karaoke-only YouTube catalog policy

**Phase 8J.12 update:** [ADR-024](ADR-024-open-karaoke-shared-playback.md) supersedes mandatory manual approval as a V2 playback prerequisite. The editorial catalog and review records remain available but are optional for open shared-session playback.

**Status:** Partly superseded by [ADR-012](ADR-012-direct-filtered-youtube-search.md) for the public approved-only search and queue gate, and by [ADR-013](ADR-013-search-only-remote.md) for public numbering and browsable catalog UI. Accepted (2026-11-18) by the approved Phase 1 catalog-foundation task. Its existing SQLite editorial records, permanent numbers, private candidates, approval/revocation history, and phone authority remain stored. No new public numbered-song workflow is planned for Phase 5. Supersedes [ADR-009](ADR-009-phone-library-tv-playback.md) where it makes downloaded or phone-owned song files eligible for the public catalog without an approved YouTube karaoke video. [ADR-010](ADR-010-official-youtube-iframe-tv.md) remains the YouTube playback route. Earlier ADRs remain as history.

## Context

YT-02 currently treats `search.list` video hits as playable candidates. Neither an embeddability flag nor a title, description, or channel name proves that a video is actual karaoke. The separate YT-01 manual video-ID field is a useful diagnostic but bypasses public catalog review. The phone has no SQLite catalog yet; its queue is session memory. K-OKE's product requirement is that every public song, search hit, suggestion, songbook entry, and queue item refer to a human-approved YouTube karaoke video.

## Decision

- The phone owns the catalog, verification decisions, categories, song numbers, public queries, and queue. The TV keeps the official IFrame Player and the existing authenticated phone connection. TV-side allowlisting is deferred; the paired phone is the policy authority for this phase.
- Every public song requires at least one approved, currently eligible YouTube video. No ordinary music video, official audio upload, live performance, reaction, or ordinary cover is catalog-eligible. Karaoke, minus-one, and purpose-made instrumental backing videos require direct human content and playback review. Search terms and metadata filters may identify **candidates only**.
- Discovery candidates are private and separate from approved catalog entries. Approval requires a recorded reviewer, date, evidence that content is karaoke, and observed picture, audio, and embedding. Rejection and revocation are recorded as immutable events. A search result is never auto-approved.
- Permanent song numbers are unique, immutable, and never reused after retirement. They identify the editorial song, independent of a YouTube upload or later video replacement.
- SQLite stores song metadata, YouTube references, categories, candidates, review events, and public eligibility state, not YouTube media or a downloaded song library. Public queries fail closed on missing approval, retirement, unavailable video, or stale YouTube metadata. Do not bundle unreviewed videos.
- Public search, suggestions, traditional songbook, queue addition, and Play Now must use the approved catalog boundary. The arbitrary-ID YT-01 control is development-only and absent from release builds. Existing generated-tone and Commons feasibility routes remain diagnostics, not public songbook entries.
- Preserve original YouTube attribution and metadata separately from K-OKE editorial song fields. Refresh or remove stored non-authorized YouTube API metadata within the provider's policy window. Use only official API and IFrame routes; never scrape, download, extract, suppress player controls, or bypass restrictions.

## Alternatives considered

Automatic keyword approval would display mislabeled music videos. Making all YouTube search results public and relying on a user to inspect them violates the karaoke-only rule. Keeping phone-owned files as equal public catalog sources would allow songs without a verified YouTube video. A TV-owned catalog would duplicate authority and conflict with the phone-managed design. TV-side allowlisting is deferred because the phone is the accepted authority in this first slice; protocol-level enforcement against arbitrary authenticated clients needs a separate contract and threat model.

## Consequences and validation

The first database migration introduces song, category, private candidate, approved video, and immutable review-event structures. No real video is seeded until it has been individually reviewed. With an empty approved catalog, public search returns a clear verified-empty state and queue/Play Now cannot receive an arbitrary result. Song numbers remain reserved when a song is retired. A video may later become unavailable or fail to embed despite prior review; eligibility must be rechecked at use time. This decision does not prove any physical TV video or authorize YouTube media storage.

YouTube's [search API](https://developers.google.com/youtube/data/reference/rest/v3/search/list) filters for embeddability but does not certify karaoke content. Its [developer policies](https://developers.google.com/youtube/terms/developer-policies) require source attribution, unmodified API metadata display, and refresh or deletion of stored non-authorized API data within 30 days. K-OKE's editorial karaoke labels must remain visibly distinct from YouTube metadata and receive a policy review before public distribution.
