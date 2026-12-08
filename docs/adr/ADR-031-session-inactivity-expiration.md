# ADR-031: TV-owned session inactivity expiration

**Status:** Accepted for Phase 12F; physical-device acceptance pending.
**Date:** 2026-12-08.

## Context

The ten-minute QR invitation expires independently of the shared karaoke session. A TV session could otherwise remain paired indefinitely while unused. Individual phone timers would disagree, and network failures must not erase saved credentials. ADR-029 requires explicit Unpair before replacing a saved TV pairing; this record defines the narrow, authenticated expiration exception.

## Decision

The TV stores one `last_activity_ms` for the entire active session in its existing encrypted atomic member record. Its own clock records authenticated user activity and real playback start/end. The inactivity limit is exactly 86,400,000 ms. Heartbeats, socket presence, automatic reconnect, snapshots, QR/PIN maintenance and passive playback progress do not update this timestamp. Active measured playback suspends expiry; when it stops, TV time is recorded and the normal limit resumes. Backward clock movement or an invalid future timestamp does not cause early expiry.

At expiry the TV atomically writes a new session identity, fresh shared PIN, empty members and an old-session tombstone. The in-memory invitation rotates, the old queue is removed, and a new session-scoped queue is prepared. If persisted state is corrupt or a write fails, authorization stays closed. Readable pre-feature records are migrated once using current TV time instead of being treated as corrupt or immediately expired.

Connected phones receive `SESSION_EXPIRED` over pinned WSS before their old sockets close. Offline phones receive the explicit result when they attempt `AUTH_RESUME` for a tombstoned session on that same TV. The result carries the original TV and session IDs but grants no member rights. The Phone deletes its secure saved pairing only after a matching result over the saved certificate pin; a network failure, newly discovered session or scanned QR is insufficient. Phone favorites and local listening history remain untouched. Joining another TV still requires manual Unpair. An intentionally ended session is distinct from an inactivity-expired session.

## Consequences and validation

The TV now persists a small activity update for meaningful actions and retains expired session IDs for later offline-phone confirmation. Phone browsing activity is coalesced before sending an authenticated `USER_ACTIVITY`; no phone timestamp is accepted. Focused fake-clock, socket and Phone pairing tests cover the timer boundary, replay/authentication, connected/offline expiration, same-TV matching and different-TV rejection. Physical Phone-to-TV release behavior remains an acceptance test; an APK build alone cannot establish it.

This record supersedes ADR-029 only for deletion after the original TV confirms automatic session expiration. It does not change ADR-019 certificate pinning, ADR-025 TV authority, ADR-028 TV-side video verification, or ADR-030 Owner PIN retirement.
