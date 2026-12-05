# ADR-004 — Phone-based primary media storage

**Status:** Superseded (2026-11-17) by [ADR-008](ADR-008-online-first-karaoke-providers.md); [ADR-009](ADR-009-phone-library-tv-playback.md) now accepts a new phone-managed library and TV-only playback design. This earlier proposal remains historical, including its TV cache assumptions.

## Context

The target catalog is about 3,000 metadata entries, but media is too large to bundle and TV-stick storage is limited and unmeasured.

## Decision

Store imported authorized media in the phone's app-managed library. Stream the selected asset to the TV; the TV keeps only a bounded, disposable cache. The phone is catalog authority.

## Alternatives considered

TV-only storage simplifies playback but complicates import and capacity. A NAS or cloud server requires extra equipment/service and is outside the personal baseline. Bundling media is infeasible and raises rights issues.

## Advantages

Simple phone import and management, small installers, and adjustable TV cache.

## Disadvantages

Phone battery, Wi-Fi, app lifecycle, and storage pressure can interrupt playback; iOS background hosting may be restricted.

## Consequences

Android host is prioritized. Validate iOS separately and offer a documented foreground-only or Android-host fallback if needed. Define cache budget after hardware measurement and invalidate it on asset changes.
