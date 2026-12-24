# Security and privacy

## Session and authority

The supported runtime uses V2 certificate-pinned TLS WebSockets (WSS). A new TV session opens automatically after consent and readiness checks; persisted-state corruption fails closed. The QR invitation binds the TV/session identity, certificate fingerprint and expiration. Guests supply the separate six-digit PIN and receive individual credentials for authenticated resume. The Owner PIN feature is retired.

The TV owns queue and playback revisions, member state and history. Command IDs, expected revisions, authenticated participant identity and replay guards protect shared operations. Keep TV-side video verification, revocation and bounded network work. A Phone may pair to only one TV/session; confirmed expiration or revocation on the saved certificate pin permits the corresponding local pairing removal. Network failure alone must preserve credentials. TV-local Manage Phones supports individual revocation.

See [ADR-025](adr/ADR-025-v2-only-session-and-v1-retirement.md), [ADR-029](adr/ADR-029-single-tv-session-per-phone.md), [ADR-031](adr/ADR-031-session-inactivity-expiration.md) and [ADR-032](adr/ADR-032-tv-local-phone-revocation.md).

## Storage and operational safeguards

- Keep private pairing credentials in the existing Android Keystore-backed storage and use atomic TV state persistence.
- Treat untrusted network identities, stale commands, invitation replay, queue races, secret leakage and storage corruption as threats. Validate identity and authorization independently.
- Release signing material stays outside Git in the protected local signing directory. Restrict the separate Phone and TV YouTube API keys to intended Android identities and API use. Never log full invitation payloads, PINs, passwords, keyed URLs or private keys.
- Development-only ADB bridges forward raw TLS traffic to an existing emulator; physical devices use the local network directly.
- Preserve the YouTube metadata retention lifecycle and independent user activity history. Keep legal consent and existing Made for Kids and player-surface safeguards intact.

The current [Privacy Policy](KOKE-PRIVACY-POLICY.md) and [Terms of Use](KOKE-TERMS-OF-USE.md) are bundled with both apps. Complete TV-side deletion, timely deletion request fulfillment, Phone YouTube attribution and device/Cloud acceptance remain open. See the [current handoff](105-CHATGPT-PROJECT-CONTEXT.md) and [project status](../PROJECT_STATUS.md) for actual validation. The [original threat model](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/10-SECURITY-AND-PRIVACY.md) remains in Git history.
