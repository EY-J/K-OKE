# 02 — System architecture

**Status:** [ADR-012](adr/ADR-012-direct-filtered-youtube-search.md) governs the public phone search: live, strictly screened YouTube API results may be shown and played without editorial approval, and must be labeled automatically filtered. [ADR-011](adr/ADR-011-karaoke-only-catalog.md) still governs the separate manually approved SQLite catalog and immutable review history. The phone owns search and queue; TV uses the existing authenticated connection and official IFrame Player. [ADR-009](adr/ADR-009-phone-library-tv-playback.md) remains in force for phone and TV roles; its phone-owned song-file public route is historical. The older diagrams below are historical. See [the direct-search report](36-DIRECT-YOUTUBE-KARAOKE-SEARCH.md).

## Current Phase 2A direction (planned)

The phone owns authorized files in private storage, SQLite metadata/rights/lyrics, download/cache policy and queue order. It offers a selected file over a session-scoped local HTTP endpoint to the paired TV. The TV keeps only current/next metadata, lyric cues and temporary Media3 buffers; it measures playback state and renders cues against the player clock. An undownloaded online source is used only through its verified permitted playback route. See [ADR-009](adr/ADR-009-phone-library-tv-playback.md) for the decision and [the Phase 2A plan](27-PHONE-LIBRARY-TV-PLAYBACK-PLAN.md#authority-and-data-flow) for boundaries. None of this production library/queue/lyrics path is implemented yet.

## Superseded online-first architecture (historical)

The phone coordinates source discovery and SQLite metadata; the TV owns queue, playback, and the local paired WebSocket session. A provider must verify that an item is actual karaoke, minus-one, instrumental, or a legitimate backing track and check current rights, availability, and permitted playback route. An authorized direct file may stream from its original host through Media3. A provider requiring an official player must use that player or a permitted handoff. K-OKE does not store a complete third-party media library or proxy online sources through the phone. Lyrics are a separate capability tied to the active player's clock. Physical device and provider behavior still require evidence.

## Superseded local-first design (historical)

```mermaid
flowchart LR
  U[Phone user] --> M[Flutter mobile app]
  M --> DB[(Phone SQLite catalog)]
  M --> LIB[(App-managed media library)]
  M <-->|paired WebSocket commands and state| T[Android TV app]
  T --> Q[(TV queue and session state)]
  T --> C[(Bounded temporary cache)]
  T -->|HTTP byte-range GET| H[Phone media host]
  H --> LIB
  T --> P[Media3 player + CDG renderer]
  P --> TV[HDMI television]
```

## Ownership and boundaries

The phone owns imported media, media provenance, and the master catalog. The TV owns the active playback session, queue order, current singer, playback clock, and a limited catalog mirror for browse/reconnect. The phone host resolves opaque asset IDs to app-managed files; the TV never receives unrestricted filesystem paths. A single host phone is assumed per session initially; extra paired controllers are deferred until conflict rules are defined.

The TV player owns the media clock. Lyrics in sidecar formats and CDG graphics are rendered against that clock, not a separate wall clock. Video with embedded lyrics uses its own picture/audio; timing verification still applies. CDG requires an independent decoder/renderer synchronized to MP3 playback.

## Session sequence

1. TV advertises or displays a QR pairing offer with endpoint, protocol version, and short-lived nonce. Phone discovers or scans, confirms the TV identity, and completes pairing.
2. Authenticated WebSocket syncs a catalog projection and TV session snapshot. The TV is authoritative for queue mutations and emits ordered state revisions.
3. Phone sends a queue command with command ID; TV validates availability and acknowledges or rejects it.
4. At playback, TV requests a short-lived media URL for the asset, then makes HTTP range requests to the phone host. TV checks asset identity and size and may cache bounded segments.
5. On disconnect, the TV reports host unavailable, stops or continues only if the complete authorized asset is already cached, and reconciles state on reconnect. This behavior needs prototype validation.

## Local-first failure behavior

The catalog remains usable without internet. A temporary Wi-Fi outage can make uncached assets unplayable. If the phone process is suspended, the host may disappear; the UI must expose that state. Cache is disposable and must not become an undisclosed second library. No remote relay or cloud dependency is proposed.

## Architecture validation gates

Validate actual TV model/OS/decoder and memory; Android host lifecycle; iOS foreground/background behavior; router isolation and mDNS discovery; range/seek behavior; lyrics clock alignment; and 3,000-entry search. Failed gates require an ADR and documented fallback before feature expansion.
