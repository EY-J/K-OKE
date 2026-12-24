# K-OKE local protocol — draft examples

**Current status (Phase 8J.14):** Runtime phone-to-TV communication is V2-only over pinned WSS. V1 examples below are historical; they do not describe an active listener, fallback, or phone-owned playback authority. See [ADR-025](../docs/adr/ADR-025-v2-only-session-and-v1-retirement.md).

**Phase 8E note:** Test-gated V2 playback commands require an expected playback revision and exact current playback ID. Accepted commands broadcast TV-owned `PLAYBACK_STATE`; reconnect snapshots include current song, status, position, duration and playback revision. The installed app rejects V2 playback commands because transport, eligibility and cutover gates remain open. See [Phase 8E report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/49-MULTI-DEVICE-SHARED-REMOTE-CONTROLS.md).

**Phase 8D note:** V2 queue commands now have a persistent TV state-machine implementation behind closed production security and eligibility gates. `SESSION_SNAPSHOT` carries TV queue revision and upcoming metadata; `QUEUE_UPDATED` broadcasts after a committed test-gated mutation. The installed app rejects all V2 queue writes with `shared_queue_security_and_eligibility_gate_closed`. V1 remains the only live queue/playback authority. See [Phase 8D report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/48-TV-AUTHORITATIVE-SHARED-QUEUE.md).

**Phase 8B implemented boundary:** The TV now routes protocol version 2 to a separate, read-only multi-client hub with typed envelopes, individual credential lookup, presence events, heartbeat and snapshot request support. The production credential provider has no version 2 participants, `JOIN_SESSION` is rejected until Phase 8C, and every v2 queue/playback mutation is rejected. Version 1 phone pairing, queue snapshot and playback remain authoritative and usable. See [Phase 8B report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/46-MULTI-CLIENT-TV-SERVER.md) and [ADR-015](../docs/adr/ADR-015-tv-coordinated-multi-device-session.md); the older future queue examples below are not implemented.

**Version 1 status:** Protocol version 1 remains provisional. Phase 4 implements phone-owned session snapshots and tagged YouTube playback events in addition to the earlier pairing, command, and media subset. [ADR-012](../docs/adr/ADR-012-direct-filtered-youtube-search.md) governs public search; the phone owns queue eligibility and order, while the TV reports measured playback state. The future TV-owned queue examples below are historical, unimplemented proposals. Examples use placeholders rather than real credentials.

## Implemented emulator subset

Each WebSocket message includes `protocol_version: 1`. The TV QR offers `pair.offer` with `tv_id`, `tv_name`, `endpoint`, one-use `nonce`, `expires_at`, and a `bridge` flag. The phone confirms the TV name, then sends `pair.request` with `tv_id` and `nonce`. The TV replies `pair.accept` with `session_id`, `session_key`, and `tv_name`, or `pair.reject` with `reason`. Example placeholders:

```json
{"protocol_version":1,"type":"pair.offer","tv_id":"opaque-id","tv_name":"K-OKE TV","endpoint":"ws://10.0.2.2:18765","nonce":"one-time-placeholder","expires_at":"2099-01-01T00:00:00Z","bridge":true}
{"protocol_version":1,"type":"pair.request","tv_id":"opaque-id","nonce":"one-time-placeholder"}
{"protocol_version":1,"type":"pair.accept","session_id":"session-placeholder","session_key":"secret-placeholder","tv_name":"K-OKE TV","session_expires_at":"2099-01-30T00:00:00Z"}
```

The authenticated socket uses `heartbeat` and `heartbeat.ack`. The phone sends `media.ready` with `command_id`, `session_id`, `asset_id: generated-tone-v1`, `url`, `grant`, and `expires_at`. The TV replies `command.ack`, then requests `GET`/`HEAD /v1/assets/generated-tone-v1` using `Authorization: Bearer <grant>`. Full responses are `200`; valid single byte ranges are `206` with `Content-Range`; invalid ranges are `416`; missing/expired bearer grants are `403`. The host sets `Accept-Ranges: bytes`, content type, length, and ETag for accepted requests.

```json
{"protocol_version":1,"type":"playback.command","command_id":"unique-command-id","session_id":"session-placeholder","action":"seek","position_ms":15000}
{"protocol_version":1,"type":"command.ack","command_id":"unique-command-id","accepted":true,"reason":"accepted"}
{"protocol_version":1,"type":"playback.status","session_id":"session-placeholder","state":"paused","position_ms":15000,"duration_ms":30000,"error_code":null}
```

`action` accepts `play`, `pause`, `seek`, or `stop`. Phase 6 persists a 30-day session on both devices. For recovery, the phone sends `session.resume` with its `session_id` and `tv_id`; the TV replies with `session.challenge` and a fresh nonce. The phone returns `session.proof` with base64url HMAC-SHA256 of `koke-resume-v1|session_id|tv_id|nonce`, keyed by its stored session key. A valid proof receives `session.resumed`; the secret is not sent on resume. `session.disconnect` carries `session_id`; TV erases its session and responds `session.revoked` before closing the socket. The phone waits briefly for the response, then deletes its local secret even if the TV is unreachable. The TV retains a bounded set of 128 command IDs to deduplicate playback commands. The prototype still uses plaintext WebSocket/HTTP and has no production identity verification or TLS. See the [API status](../docs/05-API-AND-COMMUNICATION.md) and [Phase 6 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/41-CONNECTION-RELIABILITY-AND-SESSION-RECOVERY.md).

```json
{"protocol_version":1,"type":"session.resume","session_id":"session-placeholder","tv_id":"tv-placeholder"}
{"protocol_version":1,"type":"session.challenge","session_id":"session-placeholder","tv_id":"tv-placeholder","nonce":"fresh-one-use-placeholder"}
{"protocol_version":1,"type":"session.proof","session_id":"session-placeholder","tv_id":"tv-placeholder","proof":"hmac-placeholder"}
{"protocol_version":1,"type":"session.resumed","session_id":"session-placeholder","session_expires_at":"2099-01-30T00:00:00Z"}
{"protocol_version":1,"type":"session.disconnect","session_id":"session-placeholder"}
{"protocol_version":1,"type":"session.revoked"}
```

Phase 5 current-song remote commands add optional `playback_id`; the TV returns `stale_playback` if it no longer matches the active YouTube video. The phone supplies it for current playback controls and waits for `command.ack`, then observes `playback.status` for the actual state. `replay` seeks to zero and plays the active video. Commands for the generated tone may still omit the ID. Protocol version remains 1.

```json
{"protocol_version":1,"type":"playback.command","command_id":"cmd-remote-1","session_id":"session-placeholder","playback_id":"play-example-101","action":"seek","position_ms":10000}
```

## Phase 4 implemented YouTube session extension

The authenticated `youtube.load` command includes a valid 11-character `video_id` and a phone-created `playback_id` for public session playback. The optional ID remains absent for the debug-only arbitrary-ID diagnostic. The TV acknowledges commands using the existing `command.ack` and idempotency cache. The phone then sends a revisioned `session.snapshot` containing the current entry and up to 30 upcoming entries. The TV mirrors the titles but does not choose the next song. The phone rechecks catalog or current live-result eligibility before every load.

```json
{"protocol_version":1,"type":"youtube.load","command_id":"cmd-101","session_id":"session-placeholder","video_id":"abcdefghijk","playback_id":"play-example-101"}
{"protocol_version":1,"type":"session.snapshot","command_id":"cmd-102","session_id":"session-placeholder","revision":5,"state":"loading","current":{"queue_id":"current-1","playback_id":"play-example-101","video_id":"abcdefghijk","title":"Example karaoke"},"upcoming":[{"queue_id":"queue-2","video_id":"mnopqrstuvw","title":"Next karaoke"}]}
{"protocol_version":1,"type":"playback.status","session_id":"session-placeholder","source":"youtube","playback_id":"play-example-101","video_id":"abcdefghijk","state":"ended","position_ms":180000,"duration_ms":180000,"error_code":null}
```

The phone ignores `ended` or `error` unless session, playback ID, and video ID match its current entry. It handles each terminal playback ID once, then loads the next eligible entry. On authenticated reconnect it resends its authoritative snapshot. If the TV still has the same playback ID it keeps playing; if it lost that player state it reloads the current video and, when the live phone process has a matching last position, requests a bounded seek through optional `resume_position_ms`. Phase 4.1 added a durable phone SQLite queue checkpoint. Phase 6 restores the secure pairing after process restart without QR. See [Phase 6 report](https://github.com/EY-J/K-OKE/blob/97b1c714be037f88b213f24064e665a7e4b1da64/docs/41-CONNECTION-RELIABILITY-AND-SESSION-RECOVERY.md).

## Proposed future catalog and queue examples

The examples below were drafted in Phase 0.5B. They remain unimplemented proposals; their fields and endpoint scheme are not evidence of current wire behavior.

All messages are proposed JSON objects with `protocol_version`, `type`, and an event or command ID. Exact schema, authentication, expiration, error codes, and synchronization rules need the Phase 1 feasibility prototype.

## Device pairing

The QR offer is short-lived and contains no permanent media grant:

```json
{"protocol_version":1,"type":"pair.offer","tv_id":"tv-opaque-id","endpoint":"wss://tv.local:9443/session","nonce":"one-time-random-value","expires_at":"2026-11-16T09:05:00Z"}
```

The following proposed phone-identity shape is not used by the emulator prototype:

```json
{"protocol_version":1,"type":"pair.request","command_id":"cmd-001","tv_id":"tv-opaque-id","phone_id":"phone-opaque-id","nonce":"one-time-random-value"}
```

## Connection status

```json
{"protocol_version":1,"type":"connection.status","event_id":"evt-001","session_id":"session-opaque-id","state":"connected","revision":3}
```

Possible future states include `disconnected`, `connecting`, `connected`, `host_unavailable`, and `reconnecting`. The current apps implement connection status locally; they do not send this proposed `connection.status` event.

## Song metadata and request

Metadata is separate from assets and does not imply playability:

```json
{"protocol_version":1,"type":"song.metadata","song_id":"song-opaque-id","song_number":"0123","title":"Original Test Song","artist":"Test Artist","category":"Practice","verification_status":"Needs Review","asset_available":false}
```

```json
{"protocol_version":1,"type":"queue.add","command_id":"cmd-002","session_id":"session-opaque-id","expected_revision":3,"song_id":"song-opaque-id","asset_id":"asset-opaque-id","singer_id":"singer-opaque-id"}
```

## Queue entry

The TV assigns position and revision after accepting a request:

```json
{"protocol_version":1,"type":"queue.entry","event_id":"evt-002","session_id":"session-opaque-id","revision":4,"queue_id":"queue-opaque-id","song_id":"song-opaque-id","asset_id":"asset-opaque-id","singer_id":"singer-opaque-id","position":1,"state":"queued"}
```

## Playback command and status

```json
{"protocol_version":1,"type":"playback.command","command_id":"cmd-003","session_id":"session-opaque-id","expected_revision":4,"action":"seek","position_ms":30000}
```

`action` is proposed as `play`, `pause`, or `seek`; `position_ms` applies only to seek.

```json
{"protocol_version":1,"type":"playback.status","event_id":"evt-003","session_id":"session-opaque-id","revision":5,"state":"paused","position_ms":30000,"duration_ms":180000,"queue_id":"queue-opaque-id","error_code":null}
```

Proposed states include `idle`, `buffering`, `playing`, `paused`, `ended`, and `error`. The current prototype does implement acknowledgments, bounded command-ID deduplication, and a temporary media grant; credential rotation and revisioned catalog/queue state remain open in [the API plan](../docs/05-API-AND-COMMUNICATION.md).
