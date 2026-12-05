# ADR-003 — Local-first architecture

**Status:** Superseded (2026-11-17) by [ADR-008](ADR-008-online-first-karaoke-providers.md); [ADR-009](ADR-009-phone-library-tv-playback.md) now governs phone storage and TV playback. This original proposal remains historical and is not reinstated wholesale.

## Context

Personal karaoke should remain usable without internet and avoid requiring cloud accounts or remote media hosting.

## Decision

Keep catalog, media, session control, and playback on the user's local devices and Wi-Fi. Internet is not required for the core session.

## Alternatives considered

Cloud catalog/streaming centralizes synchronization but adds recurring cost, connectivity dependence, content-rights exposure, and privacy complexity. A TV-only library removes phone hosting but strains stick storage and import UX.

## Advantages

Offline internet operation, user control of media, and no baseline cloud service.

## Disadvantages

Wi-Fi/phone availability still matters; cross-device backups and remote access are absent.

## Consequences

Provide clear disconnect states and local recovery. Local-only is not automatically secure: pair and authenticate clients on shared LANs. Any cloud feature needs a new ADR and privacy/rights review.
