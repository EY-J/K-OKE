# ADR-007 — Media3/ExoPlayer for TV playback

**Status:** Proposed (2026-11-16).

## Context

The Android TV must play streamed MP4, MKV/Matroska, and MP3 where device codecs permit, with seeking and a playback clock for lyrics.

## Decision

Use AndroidX Media3/ExoPlayer for supported media streams. Implement a separate CDG decoder/renderer synchronized to its MP3 playback clock; Media3 is not assumed to decode CDG.

## Alternatives considered

Android `MediaPlayer` has less flexible integration for the proposed stream/cache path. Bundled third-party decoders could broaden codecs but add size, CPU, licensing, and maintenance cost; consider only after device tests.

## Advantages

Android-native playback architecture, HTTP streaming support, and one clock for synchronized overlays.

## Disadvantages

Platform decoder support varies by device and encoding; custom CDG work and device-specific tuning remain.

## Consequences

Publish a tested format/codec matrix for the exact stick, including seeks and full play. Do not claim all MKV files work from container support alone. [Media3 format documentation](https://developer.android.com/media/media3/exoplayer/supported-formats).
