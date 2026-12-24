# ADR-025 — V2-only shared session and V1 retirement

**Status:** Accepted for Phase 8J.14 (2026-11-23). Supersedes the V1 runtime and migration-only coexistence portions of ADR-005, ADR-009, ADR-014, ADR-015, ADR-019 and ADR-023. Their historical records and the V2 security decisions remain preserved. ADR-024 remains the open karaoke queue policy.

## Context

The TV currently runs a plaintext V1 listener and a separate pinned-WSS V2 listener. The phone displays duplicate pairing, search, queue and remote controls. A debug build flag can exercise V2 writes, but release writes remain disabled. Live emulator tests have established V2 multi-phone playback and automatic advancement; the V1/V2 split now creates avoidable state and UI conflicts.

## Decision

- V2 over certificate-pinned WSS is the only supported phone-to-TV protocol. The V1 plaintext listener must not accept new connections or commands; no automatic fallback to V1 is permitted.
- The TV owns one durable shared queue and playback state. Authenticated V2 phones submit revisioned commands and consume authoritative snapshots. Existing V2 QR, participant PIN, individual credentials, revocation, TLS pinning and owner-only local administration remain.
- A TV-local owner action, authenticated with the existing owner PIN, activates the existing one-way V2 authority marker after secure transport and durable TV queue/player readiness checks. No phone command can activate it. A corrupt or missing marker with an existing Keystore key continues to fail closed. Debug test writes stay separate from production activation.
- The activation retains the existing configured TV YouTube API key and independently checked TV-reviewed video prerequisites. A TV-local, PIN-protected preview lets an owner inspect a video before first activation; preview never grants queue eligibility or approval by itself.
- For new installations, initial owner enrollment and opening a shared session remain TV-local. Existing V1-only installations receive an explicit instruction to join by a fresh V2 QR and participant PIN. V1 credentials are never silently converted into V2 credentials. Existing phone SQLite catalog/review and queue checkpoint files are retained but are no longer session authority.
- Search remains ordinary-title YouTube karaoke search. The phone shows one search, one shared queue, one remote and one connection state. The official TV IFrame player remains the sole karaoke playback engine. Optional TV-local review and revocation remain.

## Alternatives

Keeping V1 available indefinitely would retain duplicate authorities and a plaintext endpoint. Automatically promoting V1 credentials to V2 would bypass QR-pinned TV identity and the participant PIN. Automatically activating production writes without owner involvement would bypass the existing one-way cutover safeguard.

## Consequences and validation

Existing V1-only phones must rejoin with the TV's current V2 QR and shared PIN. No application data is deleted. A TV owner PIN is required once for production activation and for session administration. Physical Android TV behavior remains unverified until a separate device test. Phase 8J.14 reports focused regression evidence and any remaining source or runtime gaps.

**Implementation evidence:** The Phase 8J.14 source passes 63 TV JVM tests, 30 focused Flutter tests, Flutter analysis and both key-safe debug builds. The new APKs were not installed, so live two-phone joining, owner activation and retired-port behavior remain acceptance checks; see [the report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/70-V2-ONLY-ARCHITECTURE-AND-V1-RETIREMENT.md).

**Current implementation note (2026-12-03):** The optional TV Owner Review/preview UI described above was retired in later work, but the production activation code still requires a previously approved eligible-video record. On a fresh TV install that record cannot be created through the current UI, so shared-write activation remains blocked. This note records the discrepancy; it does not amend the historical decision or authorize bypassing its security checks. See [current status](../../PROJECT_STATUS.md).

**Superseded activation policy (2026-12-04):** [ADR-028](ADR-028-automatic-tv-session-readiness.md) replaces the Owner PIN activation and pre-approved-video prerequisites with automatic TV-local readiness and independent per-submission YouTube verification. The V2-only security and TV authority decisions above remain in force.
