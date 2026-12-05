# ADR-012 — Direct filtered YouTube karaoke search

**Status:** Accepted (2026-11-18) for the approved direct-search task. This partly supersedes [ADR-011](ADR-011-karaoke-only-catalog.md): a live result may be public without editorial approval when it passes the strict automatic search gate. ADR-011 still governs the separate manually approved SQLite catalog, permanent numbers, candidate reviews, and immutable history. [ADR-010](ADR-010-official-youtube-iframe-tv.md) remains the TV playback route.

## Context

The Phase 3 public interface searches only manually approved SQLite songs. The new product direction is a simple phone search that finds YouTube karaoke videos from an ordinary title or artist query, then queues or plays an eligible result. Metadata cannot prove actual karaoke content, and provider availability can change after search.

## Decision

- The phone remains search, queue, and command authority. The TV keeps its existing authenticated connection and official YouTube IFrame Player. No protocol or TV player change is required.
- Public search calls the official YouTube Data API with karaoke-specific query expansion, `type=video`, and `videoEmbeddable=true`. It deduplicates video IDs and checks the returned video's current public, embeddable, and detectable region status with `videos.list`.
- A separate conservative metadata gate requires an explicit karaoke indicator in the video title and a match to the requested song or artist. It rejects obvious music videos, official audio, live performances, reactions, ordinary vocal covers, compilations, tutorials, and ambiguous results. Title, channel, description, or status do not constitute human content verification.
- Automatically filtered results are labeled **Automatically filtered — not personally verified**. They exist only in the phone session, outside the approved catalog and review tables. Approved SQLite song `0001` and all approval history remain intact. Public browsing by category, song number, and suggestions is removed from the current UI.
- Queue insertion and Play Now accept only a result produced by the active search session or an eligible approved catalog entry. Both paths recheck their respective eligibility at use time. Known editorial rejections, revocations, and unavailable uploads are excluded from automatic results and blocked again at use time. An arbitrary raw video ID is never a public queue input.
- Failed metadata, stale session state, missing API configuration, and API errors fail closed. No unrelated results fill an empty state. The TV may still reject a video after the API indicated embeddability; that error remains visible.

## Alternatives considered

Retaining approved-only search would not meet the new direct-search requirement. Automatically writing live results into the approved catalog would falsify human approval. Sending raw YouTube IDs to the public queue would bypass the karaoke gate. Downloading media would conflict with the official-player route and rights policy.

## Consequences and validation

Each `search.list` request has a significant quota cost, so expansion stops when enough plausible unique IDs are found and uses one `videos.list` batch for details. Live metadata is kept in session memory and refreshed before queue/play actions; it is not persisted as approved content. Actual picture, sound, lyrics, and continued availability require direct playback review. A missing key means live search cannot be verified, but approved catalog history is retained.

Official references: [search.list](https://developers.google.com/youtube/data/reference/rest/v3/search/list), [videos.list](https://developers.google.com/youtube/data/reference/rest/v3/videos/list), and [YouTube API developer policies](https://developers.google.com/youtube/terms/developer-policies/).
