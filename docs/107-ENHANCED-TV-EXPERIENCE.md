# Phase 10 — Enhanced TV experience

The Join screen retains its QR, shared PIN, connection controls, guide and footer. Its right column scrolls when height is limited. The Recently Played card was removed from this connection screen at the owner's request; TV playback history remains available for phone history and known queue durations. No TV-side popularity recommendation cache exists, so Popular Songs is omitted; the TV makes no discovery request.

The Join screen's UP NEXT footer opens a TV-local queue information dialog. The remote Menu key also opens it during Stage Mode. This separate dialog shows the authoritative FIFO queue, singer nickname when recorded, song title, current playback status and an approximate wait. The temporary Stage Mode queue overlay remains unchanged.

For each row, wait equals the current song's remaining measured duration plus measured durations of preceding queued videos. The TV can reuse a duration only when its existing playback history recorded one for that video. An unknown required duration yields “Estimate unavailable”; paused playback retains a frozen estimate. The current song is excluded if it also appears in the upcoming snapshot. No queue record, ordering, protocol field, YouTube request or backpressure limit changes for estimates. Most first-time queued videos have no TV-cached duration, so later rows may show the unavailable fallback.

The existing small idle header accent remains the ambient animation. It follows the system animator-duration setting; its animated transition stops when the Activity stops or Stage Mode starts. The QR itself does not animate.

Focused JVM coverage passed: four queue waiting presentation tests, seven Join QR/layout tests, seven Stage presentation tests and two history persistence tests (20 total). The key-safe TV debug build passed: `tv_app/app/build/outputs/apk/debug/app-debug.apk` (10,768,593 bytes). No phone source changed or phone build ran. Device resolution, D-pad, QR scanning and live estimate checks remain pending because this phase did not install or launch an APK.

After the owner requested removal of Recently Played from the TV connection screen, the card and its display-only projection were removed. The history store remains in use by the phone and by queue wait estimates. The final focused Join and queue presentation rerun passed (11 tests), and the updated key-safe TV APK built successfully at the same path (10,764,799 bytes). It was not installed.
