# Current system architecture

K-OKE runs one supported V2 phone-to-TV protocol over certificate-pinned WSS. The Android TV owns the session, queue, playback identity, revisions, history and YouTube player. Flutter phones own search and presentation, and keep synchronized snapshots of TV state. The retired V1 listener is not a fallback. See [ADR-025](adr/ADR-025-v2-only-session-and-v1-retirement.md).

## Components and trust boundaries

| Component | Responsibility | Source |
| --- | --- | --- |
| Phone UI and local data | Karaoke search, Songbook, Discover, Favorites, Connection, Queue and Remote | `mobile_app/lib/main.dart`, `songbook/`, `remote_screens.dart`, `my_library.dart` |
| Phone V2 client | QR parsing, certificate pinning, participant authentication, command IDs/revisions and authoritative snapshot application | `mobile_app/lib/feasibility/shared_session.dart` |
| TV session host | TV-local owner actions, invitation/PIN, secure listener, participant credentials and revocation | `tv_app/.../PairingServer.kt`, `V2JoinAuthority.kt`, `V2SecureServer.kt` |
| TV shared authority | Command validation, queue/playback snapshots and outbound backpressure | `V2SessionHub.kt`, `V2OutboundGuard.kt`, `TvSessionAuthority.kt` |
| TV durable state | Session-scoped upcoming/current queue, playback and history persistence | `TvSharedQueue.kt`, `TvSharedPlayback.kt`, `TvPlaybackHistory.kt` |
| TV media | Existing Android WebView with official YouTube IFrame events and driver | `YouTubeWebPlayer.kt`, `TvYouTubePlaybackDriver.kt` |

## Submission and queue flow

```mermaid
sequenceDiagram
    participant Phone as Authenticated phone
    participant Hub as TV V2 session hub
    participant Store as TV durable state
    participant Others as Other phones
    Phone->>Hub: Add video ID and bounded metadata, command ID, queue revision
    Hub->>Hub: Check identity, active authority, eligibility, idempotency and revision
    Hub->>Store: Commit upcoming entry or atomic queue-to-current handoff
    Store-->>Hub: New queue and playback revisions
    Hub-->>Phone: Result plus authoritative snapshot
    Hub-->>Others: Same authoritative state
```

The TV screens search-result metadata and rejects malformed/revoked videos, but authenticated client metadata is not independently proven to have come from YouTube. No phone-supplied approval flag becomes TV approval. The current TV-local activation gate is separate from per-song review; ordinary screened results do not require individual owner approval once shared writes are active. See [ADR-024](adr/ADR-024-open-karaoke-shared-playback.md).

The existing one-way authority latch checks for a TV-reviewed eligible-video record before activating shared writes. Fresh TV installations have no such record, and the old Owner Review UI has been removed. Consequently, production activation is currently blocked on a fresh install even though the V2 join route can issue participant credentials. This is a separate unresolved application issue.

## Playback lifecycle

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Loading: TV commits first song as current
    Loading --> Playing: Matching IFrame PLAYING event
    Loading --> Error: Timeout or player error
    Playing --> Paused: Matching IFrame PAUSED event
    Paused --> Playing: Matching IFrame PLAYING event
    Error --> Loading: Explicit recovery or bounded TV retry
    Playing --> Loading: Genuine ENDED, next song exists
    Playing --> Idle: Genuine ENDED, queue empty
    Loading --> Interrupted: TV process restart
    Playing --> Interrupted: TV process restart
    Interrupted --> Loading: Explicit Play or preparation without autoplay
```

The diagram summarizes user-visible state, not every internal player callback. The TV verifies playback ID and revision, deduplicates completion events, persists the next current song before loading it, and publishes snapshots. A restored interrupted song does not auto-advance during restart. Only actual player events confirm playback; they do not prove audible sound.

## Recovery and resource limits

Phones reconnect with individual credentials, verify the pinned TV certificate, and replace cached state with a fresh authoritative snapshot. Stale commands and out-of-order events are rejected. TV queue/current/history are scoped to the active session and persisted; the TV's outbound per-client queue is bounded so one slow phone does not stall others. The WebSocket transport, QR invitation and separate shared PIN are described in [connection guide](06-CONNECTION-GUIDE.md). [Connection reliability](104-V2-CONNECTION-RELIABILITY.md) covers emulator forwarding versus physical LAN discovery.
