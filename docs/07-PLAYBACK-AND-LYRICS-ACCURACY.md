# 07 — Playback and lyrics accuracy

**Status:** The detailed physical-device verification procedure below remains proposed. Song `0001` has a human-approved YouTube karaoke video and emulator picture/audio evidence recorded in [the Phase 2 pilot](34-FIRST-KARAOKE-SONG-REVIEW.md); that evidence does not establish physical TV compatibility or full line-by-line lyric accuracy. [Phase 3](35-SMART-KARAOKE-DISCOVERY.md) keeps unreviewed discovery candidates private.

## Required status model

- **Needs Review:** newly imported, changed, or insufficiently checked; not presented as verified playable.
- **Missing Media:** association points to an unavailable/incomplete file; not playable.
- **Rejected:** wrong version, bad lyrics, broken file, inadequate rights, or failed playback with no acceptable fix; not playable.
- **Verified:** human-reviewed, present, authorized association whose audio, lyrics, timing, and TV playback checks all passed for the recorded asset and lyric checksums.

AI-generated lyrics can be used as a draft only; they never become `Verified` automatically. A checksum or rights change invalidates verification. A reviewer records date, device/build, evidence, and specific failures. A status may be per asset/version, because a song can have multiple recordings.

## Verification procedure

1. **Provenance and identity:** confirm authorization to use the media/lyrics, record source and permitted scope, capture checksums, and inspect title, artist, song number, version, duration, and file pairing.
2. **Audio:** listen to beginning, representative middle, and ending; confirm the actual recording/instrumental version, completeness, channel balance, and absence of corrupt sections. Compare to the intended lyric version; never infer match from filename alone.
3. **Lyrics:** compare every line with the recording or licensed authoritative source, including repeated sections, language, punctuation relevant to singing, and omitted/extra verses. Record the lyrics source and rights. Embedded video lyrics still need a visual/audio review.
4. **Synchronization:** play start, chorus, tempo changes, and end on the target TV. Check cue boundaries against the player clock, seek forward/backward, pause/resume, buffering, and restart. For MP3+CDG, check graphics decoding, palette/canvas, packet timing, and seek reconstruction. Record offset/corrections per asset.
5. **Playback:** on the exact TV stick, test full play and seeks with the phone host and range responses; note codec/profile, resolution, buffering, audio/video sync, and renderer errors. Verify post-reconnect behavior.
6. **Decision:** mark `Verified` only when all gates pass and checksums are unchanged; otherwise `Needs Review`, `Missing Media`, or `Rejected` with a reason. A second reviewer is desirable for sampled quality audits, but not assumed for personal use.

## Acceptance and regression

Automated checks can detect invalid cue ordering, absent files, mismatched checksums, broken CDG pairs, and duplicate song numbers. They cannot establish lyric correctness or recording identity alone. Recheck after media replacement, lyric edits, decoder changes, or target-hardware changes. Maintain a test matrix with verified assets in each supported format and an explicit list of unsupported codec combinations. Do not claim universal MKV compatibility.
