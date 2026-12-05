# ADR-029: One TV session pairing per phone

**Status:** Accepted for Phase 11F.1; physical-device acceptance pending<br>
**Date:** 2026-12-05

## Context

The Phone previously allowed a QR join to close its current socket and replace its encrypted participant credential without comparing the incoming TV/session identity with the saved pairing. A phone can be offline while its saved pairing remains valid; checking only the socket state is insufficient.

## Decision

Each Phone retains one TV ID and session ID pairing at a time. A QR invitation for a different TV or session is rejected before any socket or secure credential mutation. The user must explicitly choose **Unpair** before joining another TV or a new session on the same TV. This remains true if the old pairing is offline, expired, ended, rejected, or unreadable. A refreshed invitation for the same TV ID and session ID and authenticated resume using the saved credential remain available.

The Android secure store and Phone shared-session layer fail closed on unreadable data. Local writes/deletes are serialized so a late reconnect cannot restore an unpaired credential. Existing V2 WSS certificate pinning, guest PIN, invitation expiry, participant authentication, TV authority, and revision checks remain unchanged.

## Consequences

TV hosts can still accept multiple separately authenticated Phones. A Phone changing TVs requires one visible manual step. When an old TV is unavailable, local Unpair removes the Phone credential; the TV participant record remains until owner revocation or session end. A failed local deletion keeps the old pairing blocked.

Focused Flutter shared-session and Connection tests (52) and Flutter analysis passed in Phase 11F.1. The signed Phone release APK was built and its package/signature checked. Physical-device switching and reconnect behavior remain to be tested.
