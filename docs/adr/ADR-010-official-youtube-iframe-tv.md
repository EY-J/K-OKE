# ADR-010 — Official YouTube IFrame playback on TV

**Status:** Accepted for the YT-01 proof (2026-11-17). This adds an external-player route under [ADR-009](ADR-009-phone-library-tv-playback.md); it does not supersede phone ownership of the songbook or queue, or Media3 for phone-hosted files.

## Context

The paired phone can send commands to the TV, but Media3 cannot be used to extract or directly play YouTube streams. An approved YouTube embed is a distinct playback route. A URL entered by a user is not proof that the video is karaoke content or that embedding is enabled.

## Decision

For a temporary manual test, the phone accepts a YouTube URL or 11-character video ID and sends only the validated ID in authenticated `youtube.load` over protocol v1. The TV uses an Android WebView in Compose and the official IFrame Player API, with an HTTPS base URL derived from the actual Android application ID and a matching `origin`. The official player keeps its controls, branding and ads. The TV reports player state and errors through the existing playback status message. Media3 remains for the generated tone and authorized direct media.

## Alternatives considered

Direct Media3 playback of YouTube URLs would require a stream extraction route that is outside this proof and conflicts with provider requirements. Opening the YouTube app would not meet the embedded-player objective. A second WebSocket connection would duplicate pairing and recovery.

## Consequences and limits

Availability depends on the device WebView, network, embed permissions, autoplay policy and YouTube behavior. `command.ack` confirms receipt, not successful playback. The phone test field does not create a verified karaoke catalog entry. Physical TV compatibility, audible playback and video eligibility require separate manual checks. No YouTube media or lyrics are copied into app storage.
