# 09 — UI/UX design system

**Status:** Starter mobile and Android TV home screens implemented in Phase 0.5B. Their visual design is an initial interpretation, not a validated full design system. [ADR-009](adr/ADR-009-phone-library-tv-playback.md) assigns song search, library and queue management to the phone; TV playback displays current/next and lyrics. Earlier TV browse/queue controls below are historical proposals. See [application report](19-APPLICATION-FOUNDATION.md) and [Phase 2A plan](27-PHONE-LIBRARY-TV-PLAYBACK-PLAN.md).

K-OKE blends Philippine videoke familiarity with a restrained premium look. The proposed palette is midnight blue backgrounds, electric blue primary actions, cyan focus/progress, and gold accents for singer or queue highlights. These are semantic roles, not fixed hex values yet. Rounded controls and subtle glass surfaces are allowed when contrast and TV performance remain sound. Animations should be brief and optional under reduced-motion settings.

## TV

Lyrics are the visual priority: large high-contrast type, safe margins for overscan, clear active-line emphasis, and minimal competing motion. The TV shows pairing, current and next songs, song/singer numbers, playback controls and status; the phone manages browse/search and queue changes. D-pad focus must always be visible; back and media keys need predictable behavior. Playback errors show actionable text, including host disconnected, missing media, and unsupported encoding.

## Mobile

The phone provides title/artist/number search, categories, favorites, recent songs, queue, singer controls, remote controls, pairing, and import/verification review. Search results distinguish metadata-only, review-needed, and playable entries. Important destructive actions such as delete or unpair require clear confirmation. Android and iOS can share visual language while respecting platform permission and background behavior.

## Design validation

Test contrast, screen-reader labels, touch targets, large text, TV viewing distance, D-pad navigation, and lower-power TV animations. Do not mark the design complete from mockups alone. Record tokens, typography, iconography, and components after testing on the target display.
