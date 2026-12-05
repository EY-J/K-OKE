# 06 — Storage and media management

**Status:** [ADR-011](adr/ADR-011-karaoke-only-catalog.md) now controls the public catalog: phone SQLite stores metadata and approval history, and approved YouTube media stays with YouTube for official IFrame playback. The initial metadata schema is implemented; no song media is stored. ADR-009's phone-file public route and the 2 GB cache proposal below are historical for this catalog. The generated WAV phone host remains a feasibility diagnostic. See the [Phase 1 foundation](33-KARAOKE-CATALOG-FOUNDATION.md).

## Current Phase 2A storage direction (planned)

The phone will separate permanent authorized downloads from an app-managed, evictable file area with a configurable 2 GB initial target. It will protect pinned, favorite, current, next and actively streamed files from automatic eviction, respect actual free space, and reconcile missing files. SQLite stores metadata and file references, not media BLOBs. The TV will have no permanent song store or full catalog; only temporary player buffers and in-memory current/next/lyric data are allowed. This policy is a design decision, not tested behavior.

## Superseded online-first storage rule (historical)

SQLite stores reviewed song/provider metadata, source IDs and page references, categories, permitted search caches, favorites, recently played, and optional authorized lyric cues. It must not hold thousands of media files or complete downloaded recordings. Original media stays with its authorized online source and uses that source's permitted playback route. The TV may buffer only as allowed by the source. Each item records its own karaoke verification, rights, attribution, license reference, last availability check, and player route; a title or search hit alone is insufficient. The [Commons proof](22-COMMONS-MEDIA3-PROOF.md) reads one reviewed original in memory through Media3 without retaining it in application storage.

## Superseded phone-primary design (historical)

## Data placement

| Location | Persistent data | Temporary data |
| --- | --- | --- |
| Phone | Master metadata catalog, rights/provenance, verification records, app-managed imported media, preferences | Import staging and stream grants |
| TV stick | Session queue/singers and small catalog projection | Bounded media segments or complete assets eligible for eviction |
| Repository/installer | Code, schemas, documentation, rights-cleared tiny test fixtures only | No 3,000-song media bundle |

An import copies or otherwise retains access to a user-selected authorized file in the phone's app-managed library, records original name, size, checksum, source, and rights basis, then associates it with a catalog record. Platform-specific file-picker and storage-access semantics require validation; a transient picker URI is not assumed durable. MP3+CDG import treats the pair as two linked assets and verifies both. Deleting or changing an asset invalidates its verification and any TV cache entry. Catalog metadata can exist without playable media.

## Streaming and cache lifecycle

The TV obtains a short-lived grant for an opaque asset ID and requests bytes from the phone. Range responses permit seeking without transferring the whole file. Cache entries are keyed by asset ID plus immutable checksum/ETag; incomplete segments must never be mistaken for a complete file. Cache has a configured budget, least-recently-used eviction proposal, and a clear-cache control. Default budget is open until available storage on the exact stick is measured. A phone can revoke grants and invalidate stale entries. A cached complete asset may permit playback during a brief phone outage only after rights and session policy are decided and tested.

## Format plan

MP4, MKV/Matroska, and MP3 are container or file families, not codec guarantees. Media3 can extract these progressive containers, but actual audio/video decoding depends on device codecs and profiles; measure each target combination. CDG is a graphics stream paired with MP3 and needs its own renderer and synchronization. Standalone CDG without matching audio is not a playable song. Unsupported files remain cataloged with an explicit error/unsupported state, never silently transcoded. Transcoding, if later added, needs its own rights, battery, storage, and quality decision. [Media3 supported formats](https://developer.android.com/media/media3/exoplayer/supported-formats).

## Resilience

Use transactional imports, checksum after copy, free-space checks, cancel/retry support, and cleanup of incomplete staging. Expose host unavailable, file missing, and cache full distinctly. No remote backup or sync is included in the baseline.
