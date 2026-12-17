# Architecture decision records

ADRs record why a major choice was made. Initial records are **Proposed** until the Phase 1 prototype validates constraints. Do not silently rewrite an accepted record; add a superseding ADR, link both, and update affected docs.

| ID | Decision | Status |
| --- | --- | --- |
| [001](ADR-001-flutter-mobile.md) | Flutter for Android/iOS mobile | Proposed |
| [002](ADR-002-kotlin-compose-tv.md) | Kotlin and Jetpack Compose for Android TV | Proposed |
| [003](ADR-003-local-first.md) | Local-first operation | Superseded by ADR-008 |
| [004](ADR-004-phone-media-storage.md) | Phone primary media storage | Superseded by ADR-008 |
| [005](ADR-005-http-websocket.md) | HTTP media and WebSocket control | V1 runtime route superseded by ADR-025; historical prototype retained |
| [006](ADR-006-sqlite-catalog.md) | SQLite local catalog | Proposed |
| [007](ADR-007-media3-playback.md) | Media3/ExoPlayer TV playback | Proposed |
| [008](ADR-008-online-first-karaoke-providers.md) | Online-first karaoke providers and permitted playback | Superseded by ADR-009 for media/queue architecture; rights safeguards retained |
| [009](ADR-009-phone-library-tv-playback.md) | Phone-managed library and queue; TV-only playback | Phone-owned queue runtime superseded by ADR-025; TV-only display retained |
| [010](ADR-010-official-youtube-iframe-tv.md) | Official YouTube IFrame playback route on TV | Accepted for YT-01 proof |
| [011](ADR-011-karaoke-only-catalog.md) | Karaoke-only editorial catalog and review history | Public search/UI superseded by ADR-012/013; mandatory V2 playback approval superseded by ADR-024 |
| [012](ADR-012-direct-filtered-youtube-search.md) | Direct filtered YouTube karaoke search | Accepted |
| [013](ADR-013-search-only-remote.md) | Search-only phone remote; historical approval data retained without public numbering | Accepted |
| [014](ADR-014-persistent-pairing-and-recovery.md) | Secure persistent pairing and bounded session recovery | V1 route superseded by ADR-025; V2 credential recovery retained |
| [015](ADR-015-tv-coordinated-multi-device-session.md) | TV-coordinated multi-device session; v1/v2 authority boundary | TV-owned session retained; coexistence superseded by ADR-025 |
| [016](ADR-016-high-entropy-shared-session-invitations.md) | High-entropy QR/code invitations and individual V2 credentials | Transport and code-join availability superseded by ADR-019; credential design retained |
| [017](ADR-017-atomic-tv-queue-foundation.md) | Atomic TV queue foundation with closed write gates | Playback approval gate superseded by ADR-024; atomic queue and write gate retained |
| [018](ADR-018-test-gated-v2-playback-revisions.md) | TV playback revisions and test-gated shared controls | Accepted for Phase 8E foundation; production controls blocked |
| [019](ADR-019-pinned-local-v2-tls.md) | QR-pinned local TLS for V2 | Accepted for Phase 8F; manual code paused and production writes closed |
| [020](ADR-020-tv-owned-karaoke-review-registry.md) | TV-owned review registry with closed approval gate | Mandatory playback approval superseded by ADR-024; optional review/revocation retained |
| [021](ADR-021-tv-local-owner-pin-review.md) | TV-local owner PIN reviewer capability | Accepted for Phase 8H.1; production V2 shared writes remain closed |
| [022](ADR-022-owner-opened-shared-pin-session.md) | Owner-opened V2 session with shared participant PIN and individual credentials | Accepted for Phase 8H.2 foundation; manual PIN-only join and shared writes remain closed |
| [023](ADR-023-one-way-v1-v2-authority-latch.md) | One-way V1/V2 authority marker and cutover gates | Marker and strict gates retained; migration-only V1 runtime superseded by ADR-025 |
| [024](ADR-024-open-karaoke-shared-playback.md) | Open karaoke search results in V2 queue without manual approval | Accepted for Phase 8J.12; supersedes approval-required playback portions of ADR-011/017/020 |
| [025](ADR-025-v2-only-session-and-v1-retirement.md) | V2-only pinned-WSS session, TV owner activation and V1 retirement | Accepted for Phase 8J.14; live acceptance pending |
| [026](ADR-026-offline-songbook-metadata.md) | Independent offline Platinum source-index songbook feeding V2 discovery | Accepted for Phase 9; live acceptance pending |
| [027](ADR-027-complete-platinum-songbook-index.md) | Complete Platinum index with all source references and visible uncertain categories | Accepted for Phase 9.1; supersedes ADR-026 public filter |
| [028](ADR-028-automatic-tv-session-readiness.md) | Automatic fresh TV session readiness and TV-verified open karaoke submissions | Accepted for Phase 11E; supersedes ADR-025's owner activation and pre-approved-video prerequisites |
| [029](ADR-029-single-tv-session-per-phone.md) | Explicit Unpair before a Phone joins another TV/session; same-session resume retained | Accepted for Phase 11F.1; physical-device acceptance pending |
| [030](ADR-030-owner-pin-retirement.md) | Retire TV Owner PIN; local reopening of healthy closed sessions and view-only Manage Phones | Accepted for Phase 12D; supersedes Owner PIN administration portions of ADR-021/022/025/028 |
| [031](ADR-031-session-inactivity-expiration.md) | TV-owned 24-hour shared-session expiration and authenticated Phone unpairing | Accepted for Phase 12F; narrow expiration exception to ADR-029; physical-device acceptance pending |
| [032](ADR-032-tv-local-phone-revocation.md) | TV-local single-phone revocation with certificate-pinned Phone confirmation | Accepted for Phase 12G; supersedes ADR-030's removal of Revoke; physical-device acceptance pending |
| [033](ADR-033-youtube-metadata-lifecycle-and-open-karaoke.md) | Expiring YouTube associations while preserving audit history and TV-verified open karaoke | Accepted for Phase 13C; device acceptance pending |
| [034](ADR-034-tv-made-for-kids-playback-safeguard.md) | Deny Made for Kids and unknown-status videos before TV queue admission and playback | Accepted for Phase 17B; device acceptance pending |

Each record contains context, decision, alternatives, advantages, disadvantages, consequences, and status. Number new records sequentially; include validation evidence and supersession links when status changes.
