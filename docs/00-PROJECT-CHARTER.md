# 00 — Project charter

**Status:** Proposed foundation, 2026-11-16. **Owner:** Project maintainer. **Audience:** Personal use in the Philippines.

## Purpose and outcome

K-OKE joins a television karaoke display with a phone songbook, remote, and media manager. The target experience combines familiar Philippine videoke controls with a readable modern interface. A catalog may hold approximately 3,000 metadata entries without putting media in the installer. Playback requires user-authorized media and human-verified song associations.

## Scope

- Android TV app for playback, lyrics, queue, singer rotation, and pairing.
- Flutter phone app for Android and iOS songbook, remote, and media import.
- Local Wi-Fi pairing, command transport, and phone-hosted byte-range media transfer.
- Local catalog and temporary TV cache. No cloud account is required in the proposed baseline.

**Outside the initial scope:** bundled commercial songs or lyrics, platform downloads, DRM bypass, public distribution licensing, cloud streaming, and a claim that iOS can continuously host in the background. These can be reconsidered only with new requirements and rights review.

## Success criteria

1. A user can pair a phone and TV on an allowed local network, find an imported song, queue it, and play it with usable lyrics.
2. Every playable song has an associated authorized asset and a recorded verification decision for audio, lyrics, timing, and playback.
3. Disconnection, unsupported media, and missing assets produce clear states instead of silent failures.
4. Tests on the exact target hardware establish the supported format and performance envelope.

No numeric latency, cache size, minimum OS version, or codec promise is set before the device and prototype are measured.

## Constraints and authority

The [requirements](01-PRODUCT-REQUIREMENTS.md) define desired behavior; [ADRs](adr/README.md) record design decisions; test evidence determines what is verified. The current architecture is a proposal until the Phase 1 hardware and transport gates pass. Major changes require a new ADR and updates to affected documents.
