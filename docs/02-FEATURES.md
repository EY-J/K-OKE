# Implemented features

## Android phone

| Area | Current behavior | Source entry point |
| --- | --- | --- |
| Home | Search near the top, navigation to Songbook, Remote, Queue and Connection, responsive Dark/Light themes | `mobile_app/lib/main.dart`, `koke_theme.dart` |
| Discover | Eight categories led by Trending Now; five visible suggestions when available, five-second carousel, cached online and offline picks, exposure history | `main.dart`, `songbook/dynamic_discovery.dart`, `songbook/recommendation_rotation.dart` |
| Karaoke search | Ordinary title/artist input expands to karaoke-focused YouTube queries and screens candidate metadata; result selection can request queue addition | `songbook/live_karaoke_search.dart`, `songbook/youtube_search_api.dart` |
| Songbook | Offline Platinum Volume 59 index with original numbers, category and letter filters, local search and pagination; selection launches karaoke search | `songbook/songbook_modal.dart`, `songbook/songbook_repository.dart` |
| My Library | Phone-local Favorites and TV-authoritative Recently Played, with local history cache | `my_library.dart`, `history_cache_writer.dart` |
| Shared Queue | Current and upcoming songs, own-request indicator, reorder, remove own pending songs, clear upcoming confirmation and approximate wait estimates when timing is known | `remote_screens.dart`, `queue_wait_estimate.dart` |
| Remote | Play, Pause, seek, Replay, Next and Stop commands against TV revisions | `remote_screens.dart`, `feasibility/shared_session.dart` |
| Connection | QR scan, separate shared PIN, certificate pinning, saved credential reconnect, nickname editing and unpair | `connection_modal.dart`, `feasibility/shared_session.dart`, `singer_profile.dart` |
| Loading and sizing | Skeleton placeholders only for pending content, reduced-motion handling, responsive layout and touch targets | `koke_skeleton.dart`, `koke_motion.dart`, screen widgets |

Discover's background YouTube recommendation searches are limited to **six per day** in `dailyDiscoverySearchLimit`. Selecting a suggestion opens karaoke search; it neither plays nor queues automatically. The offline Songbook contains 7,637 distinct entries and 7,646 printed-number references; it is metadata, not bundled audio or video.

## Android TV

| Area | Current behavior | Source entry point |
| --- | --- | --- |
| Session | TV-local owner PIN, session opening, rotating ten-minute QR invitation, six-digit shared PIN, Manage Phones and revocation | `MainActivity.kt`, `PairingServer.kt`, `V2JoinAuthority.kt` |
| Shared authority | Authenticated multi-phone WSS, revision/idempotency checks, TV-local activation and one authoritative state | `V2SessionHub.kt`, `TvSessionAuthority.kt` |
| Queue | Durable current/upcoming state, atomic promotion, automatic first song and next song, restart recovery | `TvSharedQueue.kt`, `TvSharedPlayback.kt` |
| Stage Mode | Official IFrame video, current singer when known, temporary three-song queue panel and playback error recovery controls | `MainActivity.kt`, `YouTubeWebPlayer.kt`, `TvYouTubePlaybackDriver.kt` |
| Queue information | TV-local upcoming queue dialog and estimated waits when durations are known | `TvQueueWaitingPresentation.kt` |
| History and idle | Playback history after validated playing events; idle join screen with current session information | `TvPlaybackHistory.kt`, `MainActivity.kt` |
| Reliability | Reconnect snapshots, durable state, bounded listener retry and per-client outbound backpressure guard | `V2SessionHub.kt`, `V2OutboundGuard.kt`, `TvServerRetryPolicy.kt` |

The TV's current activation gate still requires its local owner authorization and existing readiness conditions. Once shared writes are active, individual karaoke search results do **not** require owner approval. Metadata screening does not guarantee a video is genuine karaoke or embeddable. See [architecture](12-ARCHITECTURE.md) and [status](../PROJECT_STATUS.md).

On a fresh installation, the approved-video prerequisite cannot currently be satisfied through the TV UI because Owner Review was retired. This blocks production shared writes even though QR/PIN joining may work; it is an unresolved application issue, not a per-song approval policy.
