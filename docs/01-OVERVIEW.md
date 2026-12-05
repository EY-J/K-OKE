# K-OKE overview

K-OKE is a two-application Android karaoke system. A phone finds karaoke-oriented YouTube results and acts as a shared remote. An Android TV hosts the session, maintains the only authoritative queue, and displays video through the official YouTube IFrame Player in an Android WebView.

The aim is a shared karaoke session in which several phones can submit eligible songs without an owner reviewing every result. The offline Platinum Volume 59 Songbook is an index for finding songs; it does not contain media or preapprove videos. See [features](02-FEATURES.md) and [content rights](08-SONG-CATALOG-AND-CONTENT-RIGHTS.md).

```mermaid
flowchart LR
    P1[Android phone 1] -->|Pinned WSS: authenticated commands| TV[Android TV: V2 session host]
    P2[Android phone 2] -->|Pinned WSS: authenticated commands| TV
    TV -->|Authoritative snapshots| P1
    TV -->|Authoritative snapshots| P2
    TV --> Q[(Durable queue, playback and history)]
    TV --> Y[Official YouTube IFrame player]
    P1 --> A[YouTube Data API search]
    P2 --> A
```

## Session at a glance

1. The TV owner opens a session locally. The TV shows a short-lived QR invitation and a separate six-digit shared PIN. Current production shared-write activation is also TV-local and PIN-protected; see [connection guide](06-CONNECTION-GUIDE.md).
2. Phones verify the TV certificate, join over WSS, and keep individual credentials for secure reconnect. The invitation lasts ten minutes; rotation invalidates the previous one.
3. Authenticated phones submit commands with IDs and expected revisions. The TV validates and broadcasts the committed result to all phones.
4. The TV durably promotes the first song, controls the IFrame player, advances on a genuine `ENDED` event, and returns to idle when the queue is empty.

**Current release limitation:** A fresh TV has no approved eligible-video record, yet production activation still requires one and the retired Owner Review UI cannot create it. Pairing can succeed while shared Add and Remote remain unavailable. See [current status](../PROJECT_STATUS.md).

V1 phone-owned queue and plaintext connection paths are retired. [ADR-025](adr/ADR-025-v2-only-session-and-v1-retirement.md) records this architecture; [ADR-024](adr/ADR-024-open-karaoke-shared-playback.md) records open karaoke search eligibility. Historical design reports may describe superseded behavior.

**Evidence boundary:** Source and emulator tests do not establish compatibility with every physical Android phone or TV. See [compatibility](03-COMPATIBILITY.md) and [current status](../PROJECT_STATUS.md).
