# ADR-033: Expiring YouTube associations with open karaoke

**Status:** Accepted for Phase 13C (2026-12-09). Device acceptance pending.

## Context

Earlier Phone review rows and the TV review registry permanently combined K-OKE decisions with YouTube video IDs, titles, channels, and unrestricted free-text notes. Favorites, Recently Played, Discover caches, and recommendation exposure history also retained YouTube-derived fields. K-OKE must refresh or remove non-authorized API Data within the applicable 30-day period, while keeping user activity and moderation history. The owner approved removal of legacy free-text review notes and TV reasons because their provenance cannot be established.

## Decision

- Preserve review action, reviewer, original decision time, and K-OKE-owned flags in an immutable Phone audit table and the TV registry's ID-free audit events. Give decisions random internal IDs. Never preserve a hash, encrypted copy, or other permanent representation of an expired YouTube ID.
- Treat video ID, title, channel, thumbnail, and the link to a review as temporary data. Save the actual successful `videos.list` retrieval time. Refresh due associations after 25 days; remove them at 30 days if no valid refresh succeeds. Confirmed unavailable videos lose their temporary link sooner. Network or quota failure alone does not establish that a video was deleted.
- Keep the Phone catalog upgrade transactional. Archive and verify every decision and foreign key before permitting expirable legacy event rows to be removed. Existing installations with unreadable data fail the upgrade rather than silently replacing it. Unknown-age legacy metadata is hidden pending a bounded refresh; if it cannot be revalidated, its association is removed.
- Preserve Favorite selection and original play timestamps using K-OKE identifiers. Expired or unverifiable YouTube details become a generic unavailable state. Removing a Recently Played entry also removes its local cached metadata; a later new playback may appear again.
- Continue automatically admitting authenticated guests' requests **only after independent TV `videos.list` verification and existing eligibility checks**. Active revocations are enforced. When a revocation's video association expires, the decision remains in the audit, but a returning video is a new candidate and must pass the same current TV verification. No TV-local approval step is introduced.
- TV queue and history remain TV-owned. Old session files are removed when a session expires. Metadata in a long-lived active queue or history is scrubbed when its retrieval age reaches 30 days; an old queue entry cannot be used for playback without a new verified add.

## Consequences and limits

- A historical video-specific revocation cannot be guaranteed after its YouTube association is deleted. The TV still independently checks any returning candidate. This is an explicit limitation of the owner-approved open-karaoke policy.
- Metadata maintenance runs when the apps are used and on TV's scheduled maintenance cycle. A device that remains powered off cannot make network requests; cleanup occurs on the next app start. No background service or new API key is introduced.
- The permanent audit no longer includes legacy free-text explanations. No other application-owned Favorite, playback timestamp, or Songbook record is discarded.

## Alternatives considered

- Mandatory TV approval for every request: rejected by the owner because it changes the open-karaoke experience.
- Retaining hashes, encrypted IDs, or a hidden backup of expired associations: rejected because they still derive from YouTube data.
- Dropping all review records: rejected because K-OKE-generated decisions and timestamps are independent audit history.

## Validation

Focused migration tests use legacy rows, foreign-key checks, failure rollback, successful and failed refreshes, Favorite/history preservation, and old exposure cleanup. TV tests cover legacy registry migration, revocation expiry, independent verification on re-entry, and queue/history scrubbing. Debug APK builds and physical-device verification are separate gates.
