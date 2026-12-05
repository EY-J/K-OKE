# 01 — Product requirements

**Status:** The table below is the original requirements draft. [ADR-009](adr/ADR-009-phone-library-tv-playback.md) and the [Phase 2A plan](27-PHONE-LIBRARY-TV-PLAYBACK-PLAN.md) govern current phone-library/queue and TV-only playback requirements; old TV-owned queue/catalog rows are superseded. Pairing and generated-tone playback are implemented only in the Phase 0.5C prototype; the production library remains planned.

**Current primary requirement:** phone stores and manages only authorized karaoke, minus-one, instrumental or legitimate backing-track assets, with SQLite metadata/queue/lyrics and an authenticated local host. TV plays and displays selected songs, keeps only temporary buffers, and holds no permanent library. Online discovery remains provider-specific; a result never implies download or playback permission. Use free resources.

## Original requirements table (historical where it assigns TV queue/catalog storage)

| ID | Priority | Requirement | Acceptance evidence |
| --- | --- | --- | --- |
| TV-01 | P0 | TV shows pairing and a readable full-screen player with playback state. | Physical TV walkthrough. |
| TV-02 | P0 | TV owns the active queue and singer rotation for one session. | Queue ordering and reconnect tests. |
| TV-03 | P0 | TV plays authorized MP4 and MP3 assets streamed with range requests when the device supports their codecs. | Device codec matrix and seek tests. |
| TV-04 | P1 | TV plays tested MKV and MP3+CDG; a dedicated CDG renderer handles graphics packets. | Physical-device format and sync tests. |
| TV-05 | P1 | TV provides browsable catalog and bounded temporary media cache. | Offline/restart/cache eviction tests. |
| MOB-01 | P0 | Android and iOS phones browse/search metadata by title, artist, song number, and category. | Platform UI and search tests. |
| MOB-02 | P0 | Phone imports authorized assets into an application-managed library and records provenance. | Import, move/delete, and rights metadata tests. |
| MOB-03 | P0 | Phone pairs by QR and controls queue/playback over local Wi-Fi. | Pair, revoke, reconnect, duplicate-command tests. |
| MOB-04 | P0 | Android host streams media while a user-visible hosting session is active, subject to OS policy validation. | Foreground/background/lock-screen tests. |
| MOB-05 | P1 | iOS controls the TV and manages files; sustained background hosting has a separate feasibility gate. | iPhone lifecycle test; document fallback. |
| MOB-06 | P1 | Favorites and recently played are local and survive app restart. | Persistence tests. |
| CAT-01 | P0 | Catalog metadata is separate from assets and can scale toward 3,000 entries. | Search performance and data-integrity tests. |
| CAT-02 | P0 | Only a fully verified, present, authorized association is marked playable. | Status transition and negative tests. |
| SYS-01 | P0 | Pairing, commands, and streams are restricted to the intended local session. | Unauthorized client and expired-session tests. |
| SYS-02 | P0 | Loss of host or Wi-Fi is visible and does not corrupt queue/catalog state. | Disconnect/recovery tests. |

## Core journey

Import authorized media on the phone → review catalog match and lyrics → pair phone and TV → browse/search → add singer and song to queue → TV requests media from phone → display synchronized lyrics → record playback outcome. A song missing media or verification stays visible as metadata but cannot be launched as a verified song.

## Nonfunctional requirements

- **Readability:** lyrics and focused controls must remain legible at television viewing distance; test on the actual TV.
- **Reliability:** persistent catalog and queue changes use transactions and explicit error states; command acknowledgments prevent silent loss.
- **Privacy:** local-only baseline, minimal retained personal data, revocable pairing, no imported media in telemetry.
- **Accessibility:** TV D-pad focus, mobile screen-reader labels, contrast and text sizing are design and test requirements.
- **Performance:** measure startup, 3,000-entry search, seek, buffering, and CDG rendering on target hardware before setting thresholds.

## Known limitations and unresolved scope

The exact TV stick is unknown. Per-codec support, iOS background phone hosting, local-network restrictions, concurrency between multiple phones, and a licensed catalog source are open. See [risk register](14-RISK-REGISTER.md).
