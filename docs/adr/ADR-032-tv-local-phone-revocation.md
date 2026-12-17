# ADR-032: TV-local individual phone revocation

**Status:** Accepted for Phase 12G; physical-device acceptance pending.
**Date:** 2026-12-08.

## Context

ADR-030 retired the Owner PIN and removed Revoke from Manage Phones. That left offline paired devices in the TV member list with no local way to remove one. A phone may also appear to reconnect forever when its saved development relay endpoint is unavailable, even though its pairing survives an ordinary APK update.

## Decision

The TV's local Manage Phones dialog may revoke one selected member after an explicit confirmation. This action is not a V2 participant command and does not require the retired Owner PIN. The TV persists the revoked flag in its existing encrypted member record before notifying the member. It sends an online member a targeted `PARTICIPANT_REVOKED` event and closes that socket. A revoked offline member receives the same response upon `AUTH_RESUME` to the original TV. Both responses contain the original TV, session, and member IDs but grant no queue or playback rights.

The Phone accepts that response only on its saved certificate-pinned WSS connection and only when all three IDs match its saved pairing. It then removes only the saved pairing; local favorites and playback history remain. A network failure, another TV, or an unrelated participant event cannot authorize deletion. A same-session QR scan first attempts the saved credential, avoiding duplicate membership. A failed network attempt exits the visible loading state while bounded background retry may continue.

## Consequences

Physical access to the TV remote now permits removal of one phone; ordinary connected phones cannot administer other members. Revoke does not end the shared session, clear its queue, or disconnect other phones. The Owner PIN remains retired and End Shared Session remains absent. This record supersedes ADR-030 only where it removed TV-local individual Revoke; all other V2 security and TV authority decisions remain.
