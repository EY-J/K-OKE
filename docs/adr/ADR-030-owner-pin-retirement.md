# ADR-030 - Retire the TV Owner PIN

**Status:** Accepted for Phase 12D (2026-12-08). Supersedes the Owner PIN administration portions of ADR-021, ADR-022, ADR-025, and ADR-028. Their guest authentication, V2 transport, TV authority, and independent video-verification decisions remain.

## Context

The TV now opens a shared session automatically on a genuinely fresh install. An Owner PIN setup control remained visible even though guests did not need it to join or use ordinary queue and Remote actions. The PIN also guarded session end, individual phone revocation, and reopening a deliberately closed session.

## Decision

- Remove Owner PIN enrollment, storage access, prompts, and authorization from the TV application. The six-digit **guest** PIN remains mandatory for fresh QR joining; it is never an administrator credential.
- A healthy, explicitly closed session can be reopened from the local TV screen. The action creates a new session ID, guest PIN, and QR invitation. The TV's **New Invitation** action rotates the guest PIN and QR together without dropping established members; automatic ten-minute QR expiry continues to rotate the QR only. A missing or unreadable encrypted member store cannot be reopened. No phone network command can invoke reopening or PIN rotation.
- Manage Phones remains a view of connected and offline paired devices. Remove its Revoke and End actions because authenticated guest membership is not administrative authority. Existing stored revocations and eligibility decisions remain enforced.
- Keep the one-way V2 authority marker, pinned WSS, certificate verification, invitation expiration, individual encrypted credentials, replay/revision checks, TV-owned queue, and independent TV YouTube verification. A readable empty registry remains valid; corrupt persisted state fails closed.

## Consequences and alternatives

There is no Owner PIN or owner account to configure. TV-local reopening requires physical access to the TV, but ending a session and revoking a single phone are no longer available from the product UI. Removing those controls is safer than granting destructive administration to every connected guest or reusing the guest PIN. Previously revoked credentials remain blocked. A future administrative design would require a separate, explicit authorization decision.

TV 0.5.2 was the first signed local build with this change. TV 0.5.3 retains it alongside automatic session expiration. Physical-device acceptance remains pending.
