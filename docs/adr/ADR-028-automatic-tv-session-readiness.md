# ADR-028 — Automatic TV session readiness with independent video checks

**Status:** Accepted for Phase 11E (2026-12-04). Supersedes ADR-025's Owner PIN session activation and pre-approved-video prerequisites. ADR-025's V2-only transport, one-way authority latch, TV queue/playback ownership, and Owner PIN administration remain.

## Context

An empty approved-video registry is normal on a fresh TV, but ADR-025's activation predicate required a pre-approved video. The retired review UI made production queue writes unreachable. The open-karaoke queue also screened phone-supplied metadata without independently checking its provenance.

## Decision

- A truly never-created encrypted member store may auto-open one shared session on TV startup when TLS, TV API configuration, eligibility storage, and the authority marker are usable. The TV generates a new session identity, six-digit guest PIN, and ten-minute QR. Ordinary restart restores the same session. An unreadable/missing-with-key store fails closed; an explicitly ended session stays closed until a TV-local Owner PIN action reopens it.
- The TV activates its existing durable, one-way V2 authority marker after the session is open, pinned WSS is ready, the TV YouTube API key and durable queue/player are available, the eligibility registry is readable, and V1 is disconnected. This is a TV-local startup action, never a phone command. An empty *readable* registry is valid. Owner PIN remains required for privileged local administration, including reopening, ending, and revoking a phone; it is not a prerequisite for initial guest queue/remote use.
- Each new open-karaoke `QUEUE_ADD` is verified by the TV's restricted YouTube `videos.list` request for status, content details, and snippet. The TV requires a public, processed, embeddable video with independently returned, bounded karaoke-related title/channel metadata and no revocation. Unknown, private, unembeddable, region-ambiguous, network-failed, or malformed responses fail closed. Phone-supplied title/channel and approval flags do not establish eligibility or become persisted queue metadata. Verification runs off the synchronized WebSocket hub; command ID, authentication, queue revision, playback revision, ownership, replay, and atomic persistence checks remain at commit time.
- The existing official IFrame player still determines actual playback. Metadata screening cannot guarantee that a video has playable karaoke audio. Failed verification does not queue or play a video.

## Consequences

An authenticated guest with a current TV snapshot and singer nickname can add a verified video and use Remote without Owner PIN activation. A configured TV API key is mandatory; missing or invalid local configuration leaves shared writes closed. An existing corrupted eligibility or member store does not become an empty allowlist or a fresh session. The TV needs Internet and a valid release-certificate API restriction for video verification. Physical TV and phone pairing, video picture, and audio remain separate acceptance checks.
