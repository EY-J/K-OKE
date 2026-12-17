# ADR-034: TV Made for Kids playback safeguard

**Status:** Accepted for Phase 17B (2026-12-16). Live and device acceptance pending.

## Context

YouTube's Developer Policies require API clients to look up the Made for Kids designation of each embedded video. Designated videos require tracking and data-collection handling that the current official IFrame WebView integration does not provide. The TV already independently requests the `status` part of `videos.list` for open karaoke admission but previously ignored `status.madeForKids`.

## Decision

- Admit a video only when the independent TV response explicitly contains Boolean `status.madeForKids: false` and all existing availability and karaoke checks pass. Treat true, missing, malformed, API error, and unavailable responses as ineligible.
- Recheck with the same TV verifier on a worker before each new IFrame load or restored cue. Do not embed when verification fails. Retain existing playback identity checks so an older result cannot load a superseded song.
- Keep the Phone search, TV-owned queue, player controls, and original YouTube metadata unchanged. No new user or device identity, Cloud setting, database field, or cache is introduced.

## Consequences and limits

This excludes designated Made for Kids content from K-OKE playback instead of trying to alter the embedded player's tracking behavior. It adds one TV `videos.list` request for each new player load or cue, in addition to the independent queue-admission request. A successful lookup does not prove future status will remain unchanged while a video is already playing. Live API behavior, physical devices, and formal policy review remain unverified. Other publication blockers are independent of this decision.

## Validation

Focused parser, playback-driver, and playback-state JVM tests passed (30). No live API request, APK build, installation, emulator, or physical-device test was performed.
