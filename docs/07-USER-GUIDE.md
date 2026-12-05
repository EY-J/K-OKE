# Use K-OKE

## Phone: find a song

- **Home search:** Enter a title or artist. K-OKE searches YouTube for karaoke-oriented results and screens their metadata. Results are not a general music catalog and availability can change.
- **Discover Songs:** Browse Trending Now and the other current categories by swiping or the automatic carousel. Suggestions rotate from cached online metadata and offline Songbook pools; tapping a song opens the same karaoke search. Background recommendation requests have a six-search daily budget.
- **Songbook:** Open the offline Platinum Volume 59 numbered index. Browse categories and letters, search by title/artist/number, and tap a row's search action. Songbook numbers identify the printed source index, not a YouTube video.
- **My Library:** Save Favorites locally on the phone and view Recently Played from TV playback history. A source-only favorite opens karaoke search before a video can be queued.

## Phone: queue and remote

1. Join a TV session from **Connection**, set a singer nickname, and wait for the TV's current state. Shared controls become available only when the TV reports active authority.
2. Choose an eligible karaoke result and add it to the queue. The TV records the authenticated requester's identity and current nickname; the phone cannot overwrite another participant's identity.
3. Open **Queue** to see the current song, upcoming order and own-request marker. Reorder upcoming entries, remove your own pending request, or confirm **Clear all** to remove upcoming songs. Clearing upcoming does not end current playback.
4. Approximate waiting times appear when the TV has enough current and queued duration information; unknown durations remain unavailable rather than guessed.
5. Open **Remote** for Play/Pause, seek, Replay, Next and Stop. Commands include an expected TV playback revision; a stale command is rejected and the phone refreshes from the TV. A successful command receipt is not the same as a confirmed IFrame `PLAYING` event.

## TV: host the session and sing

The Join screen shows the current invitation QR, shared PIN, connection count, New Invitation, Manage Phones and a quick guide. A genuinely fresh TV opens its session and readies shared playback automatically. The separate TV-local Owner PIN protects administration: reopening an ended session, revoking a phone, and ending a session. Manage Phones confirms before revocation or session end.

When a song starts, **Stage Mode** shows the official YouTube video. A temporary upper-right **UP NEXT** panel shows at most three upcoming songs and slides away after about six seconds. The phone Queue retains the complete upcoming list. The TV can also show a queue-information dialog with available wait estimates; unknown durations are not invented. Current singer name appears when queue metadata includes one.

The TV promotes the first eligible song automatically while idle, advances only once per genuine player `ENDED`, and returns to idle when no upcoming songs remain. If playback times out or fails, the TV presents recovery controls where available; it does not silently claim audio succeeded. Recently Played is recorded after validated playback and synchronized to phones.

## Connection and account data

Connection stores an individual phone credential for secure reconnect and a singer nickname for future requests. **Unpair** removes the phone's saved relationship through the existing flow. Rotating a QR invalidates that invitation, not an already authenticated session. TV restart recovery restores its durable current and queue state, then phones refresh from authoritative snapshots.

For installation and common failures, see [phone installation](04-PHONE-INSTALLATION.md), [TV installation](05-TV-INSTALLATION.md), and [troubleshooting](08-TROUBLESHOOTING.md).
