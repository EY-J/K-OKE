# ADR-008 — Online-first karaoke sources and provider-specific playback

**Status:** Superseded (2026-11-17) by [ADR-009](ADR-009-phone-library-tv-playback.md) for primary media storage, delivery, and queue authority. This accepted historical decision had superseded [ADR-003](ADR-003-local-first.md) and [ADR-004](ADR-004-phone-media-storage.md); its karaoke-first, free-resource, and per-source rights safeguards continue under ADR-009. The Phase 0.5C phone-hosted test tone remains a feasibility fixture.

## Context

K-OKE's confirmed product direction is online-first and karaoke-first. A local-first library of thousands of phone-stored recordings would require media acquisition, storage, and rights that the product does not have. Search results from general music services can contain vocal songs or ordinary music videos that are not karaoke. Free source access, creator permissions, and playback restrictions vary by provider. The project must avoid paid APIs, subscriptions, hosting, scraping, unauthorized downloads, extraction, and DRM circumvention.

## Decision

- Discover actual karaoke videos, instrumentals, minus-one versions, or legitimate backing tracks through independent source providers. A search hit is a candidate, not a verified or playable catalog item. Display it as a karaoke result only after its content type, source identity, rights/terms, current availability, and permitted playback route are checked. Recheck when a source changes.
- Keep source discovery, metadata management, playback authorization, media playback, and lyrics synchronization as separate responsibilities. A provider declares capabilities and uses its own authorized player route. A direct file with suitable permission may stream from its original host through Media3; a source requiring an official player must use that player. Do not proxy, cache, or extract third-party streams against their terms.
- Keep SQLite for song metadata, provider IDs/references, source-specific search caches with expiry, categories, favorites, recent plays, and optional authorized lyric-cue metadata. Do not build a database or APK containing thousands of downloaded media files. Media stays hosted by its authorized source. User-owned file support, if later retained, is a separate optional route.
- Prefer free APIs and hosting with documented usage limits. No paid API, subscription, streaming provider, database service, or hosted backend is required for the baseline. A provider is enabled only when its zero-cost path and playback permissions are verified. Attribute creators, sources, and licenses per item.
- The TV remains authority for queue and playback state; the phone coordinates discovery and metadata. Existing local pairing, WebSocket control, and the original phone-hosted test tone remain intact while online providers are proven.

## Alternatives considered

The earlier local-first phone media library offers offline use but conflicts with the confirmed online-first product and could encourage large unauthorized media collections. A single online provider would simplify code but make availability, quota, and player constraints a single point of failure. A paid karaoke catalog conflicts with the strict free-resource requirement. Generic music search would produce many non-karaoke results. Downloading or relaying online media would add rights and provider-policy risks.

## Advantages

Small installers and storage use; multiple independent sources; provider-specific compliance; catalog metadata and preferences remain local; content can be revalidated before playback.

## Disadvantages

Internet access, source uptime, changing licenses/availability, quotas, and player-specific TV behavior affect the song list. Some providers offer embedded lyrics only and no separate timed cues. A source may be discoverable but unusable in the TV app. The free catalog size and Philippine coverage are unverified.

## Consequences

Update the architecture, catalog, storage, API, rights, and roadmap documents to reflect online-first operation. Preserve the Phase 0.5C local fixture as regression coverage. Introduce a source-provider contract and metadata-only schema only after proving at least one provider's authorized TV playback. Record each provider's API, quota, license, player, attribution, cache, and lyric rules. The initial [Commons Media3 proof](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/22-COMMONS-MEDIA3-PROOF.md) checks one reviewed CC BY-SA 3.0 file; it does not grant permission for all Commons items or establish physical-device compatibility. Prior decisions remain in the repository for historical context.
