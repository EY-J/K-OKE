# Screenshot inventory for publication

This directory contains **historical, real application screenshots** from many development phases. A filename alone does not prove that a screen matches the current V2 UI or is safe to publish. The inspected `mobile-responsive-home-412x914.png` and `global-ui-light-songbook.png` show phone Home and Songbook without a visible QR, PIN or credential; these are the only images linked from the new README.

The [file-by-file publication inventory](PUBLICATION-INVENTORY.csv) covers all 230 PNGs: **2 approved, 25 requiring a current recapture, and 203 excluded**. Seven exact duplicate pairs were detected by SHA-256. The 228 unapproved PNGs are Git-ignored; the originals remain on disk. Seven additional historical `docs/phase4-*.png` files are also excluded by `.gitignore`.

## Reviewed phone images

- [Home](mobile-responsive-home-412x914.png) — search, navigation and Discover on a phone-sized emulator.
- [Songbook](global-ui-light-songbook.png) — category controls and numbered entries in Light Mode.

## Reviewed TV images

No current TV screenshot has been selected for the public README. Historical TV captures in this directory may show old layouts or invitation credentials; review them individually before reuse.

Before staging another image, inspect it visually for a live or historical QR payload, six-digit shared PIN, owner PIN, API key, participant identifiers, personal data and obsolete V1 UI. **Do not publish an image containing an actual QR invitation or PIN**, even if the invitation has since expired. Capture a new screen with the credential area cropped or redacted, or omit that view. Do not publish an unreviewed screenshot simply because it is in this folder.

## Capture checklist for current builds

| App | Screens to capture on a test session |
| --- | --- |
| Phone | Home, Discover/Trending, karaoke search results, Songbook, Queue, My Library, Connection, Remote |
| TV | Join screen with QR/PIN fully cropped or redacted, Manage Phones with test-only labels, Stage Mode without third-party video frames, queue information dialog |

Historical implementation reports still link to some excluded screenshots. Those links need a deliberate archival/publication decision before all historical reports are presented as complete GitHub documentation.

For each capture, record app version and device/resolution in the filename or caption; check Dark/Light mode where relevant. Keep images under `docs/screenshots/` with descriptive names, then add links only after confirming that each file exists and contains no active secret. Current physical-device screenshots and an approved current TV set are still missing.
