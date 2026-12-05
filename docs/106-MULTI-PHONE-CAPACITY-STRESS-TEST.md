# Multi-phone V2 capacity and reliability investigation

## Phase 7 outbound backpressure protection (2026-12-01)

Inspection of the pinned Java-WebSocket **1.6.0** binary found that `WebSocketImpl.send(String)` serializes a frame and appends its `ByteBuffer` to a public, unbounded `LinkedBlockingQueue` named `outQueue`. The selector later peeks, writes, and removes each frame. `send` therefore confirms queuing, not network delivery. The library exposes the pending frame buffers and their remaining byte counts but has no per-message receiver acknowledgment. The TLS channel also has one output buffer; normal OS/TLS buffering is outside the application queue metric. The previous hub send path did not inspect `outQueue`, so a peer that stopped draining could retain arbitrarily many application frames.

The TV now routes all V2 application messages, including protocol rejections, through one `V2OutboundGuard`. It reads the **actual library queue** immediately before each send and admits a frame only if the socket would remain at or below **256 KiB** and **32 pending frames**. The byte estimate uses the UTF-8 serialized payload plus the maximum ten-byte unmasked server-frame header. The limits are per connection and configurable in the guard constructor; they do not change the 32-socket, 16-invitation-join, or 30-upcoming-song limits. Thirty queue entries each have bounded title, artist, and channel metadata (160/120/120 characters), leaving room for several full authoritative snapshots inside 256 KiB while cutting off sustained non-draining peers. This adds no second application queue or worker. App sends to one socket are serialized, and the existing hub continues to order broadcasts and revisions.

On attempted overflow, the guard immediately closes **only that socket** with policy code 1008. It cannot queue a useful graceful close frame behind a stalled outbound queue. The existing hub close callback removes the online socket and publishes presence; the saved authenticated member remains eligible for normal pinned-WSS resume and a fresh authoritative snapshot. No queue command is rolled back or replayed by the guard. The guard retains no per-socket collection after close, so a closed socket can be reclaimed by the library. It records bounded peak-queue and disconnect counters without credential data.

The focused loopback test uses ten authenticated clients and a real `WebSocketImpl` queue. It injects a stopped-drain backlog into one socket, then verifies that the guard disconnects it, nine healthy clients receive ordered queue revisions, and the same member resumes and receives the latest snapshot. A separate focused case repeats frame-count overload and authenticated resume three times. The opt-in ten-minute test uses the production guard with ten loopback clients, one delayed reader, controlled queue mutations and playback advances, periodic reconnects, and one forced transport backlog. Synthetic injection deliberately exceeds the configured budget so the test can prove detection; injected bytes are **not** evidence of production-admitted bytes.

**Phase 7 sustained result: PASS, 601.9 seconds.** Ten clients joined successfully. The run committed 40 adds and 39 removals, simulated 9 TV-owned completion advances, completed 9 periodic authenticated reconnects plus 1 backpressure disconnect/recovery, and checked authoritative queue/current-song snapshots throughout. No test assertion, unexpected exception, or connection attempt failed. Normal-client queue-broadcast latency was **p50 1.42 ms, p95 3.13 ms**; the deliberately delayed reader's p95 was **265.10 ms**. Reconnect-to-current-snapshot p95 was **8.33 ms**. Compared with Phase 6's 1.27/2.09 ms broadcast and 5.82 ms resume p95, these figures do not show a latency improvement; run scheduling and workload differ. Test-JVM used heap started at **118,851,928 bytes**, peaked at **136,913,360 bytes**, and ended at **94,601,448 bytes**; the peak is below Phase 6's 142,141,568 bytes, but this does not prove a memory improvement on Android. A sparse host worker-process sample showed about **220 MB working set** and **7.6 seconds cumulative CPU** during the run. Android TV CPU/memory were not measured.

The largest **admitted pending-plus-next frame estimate** was **2,643 bytes**, with at most **1 actual pending frame seen before a send** in this controlled traffic. The forced test backlog was **1 MiB injected directly into the library queue**, exceeded the configured 256 KiB ceiling, and caused the expected single backpressure disconnect; it must not be reported as normal application backlog. The focused tests separately cover the 32-frame count ceiling and three consecutive overload/resume cycles. The final focused TV run passed **64 tests** (socket, join authority, queue, playback) and skipped the opt-in soak; the soak passed separately. The key-safe TV debug build passed and produced `tv_app/app/build/outputs/apk/debug/app-debug.apk`; it was not installed. The mobile app was unchanged and not rebuilt.

This is JVM loopback validation using the production hub and Java-WebSocket implementation, not a live Android TV WSS or physical Wi-Fi test. The 256 KiB/32-frame check covers V2 **application sends**; library-generated handshake, ping, or close frames are outside this check, although the existing idle/connection liveness handling bounds their lifetime. A slow peer can still hold data in OS/TLS buffers, and a receiver may disconnect after the TV commits a command but before it sees the acknowledgment. Existing command-ID duplicate protection and resume snapshots preserve TV state; device testing is still needed to observe behavior on a real TV and phone.

## Phase 6 production reliability follow-up (2026-12-01)

The earlier results below remain the baseline. This follow-up exercised the same production hub, join authority, queue, and playback handlers with ten real loopback WebSocket clients for **606.4 seconds**. The opt-in sustained test passed with ten authenticated clients, 41 accepted adds, 40 removals, 10 completion advances, and 10 authenticated reconnects. It verified an authoritative snapshot after each reconnect and periodic queue/current-song convergence across all ten clients. One client's application-side reader deliberately waited 250 ms per message. Normal recipients' queue-broadcast latency was p50 **1.27 ms**, p95 **2.09 ms**; the slow reader's p95 was **265.88 ms**. Resume-to-current-snapshot p95 was **5.82 ms**. These are test-host loopback timings, not Wi-Fi or TV-device measurements, and differ in workload from the earlier 2.65/7.21 ms baseline. No unexpected exception occurred in the passing run. An earlier run stopped at 62 seconds because the test asserted the server's close callback before that asynchronous callback completed; the harness now waits for the callback and the full run passed.

The test JVM reported used heap of 117,967,736 bytes at start, 142,141,568 bytes at the highest sampled point, and 89,755,560 bytes at finish. A sparse host-process sample during the run showed about 220 MB working set and 7 seconds cumulative CPU; this is **not** Android TV CPU or memory. The sustained run used the existing 30-upcoming queue cap and simulated a single TV-owned playback transition; it did not stream video. No physical devices were used. The TV emulator's K-OKE process was stopped during inspection, so the real TV WSS listener, Android lifecycle, Stage UI, and player were not part of this run.

Two source-level defects justified small production changes:

- The phone's saved-session reconnect loop stopped scheduling retries after six failures. A longer foreground TV outage could leave the phone disconnected indefinitely until manual retry or app resume. It now keeps the existing exponential delays, caps at 30 seconds plus less than one second of jitter, and continues only while a valid saved pairing remains eligible. Invalid credentials, changed certificates, ended sessions, unpair, and disposal still stop retrying. Reconnect continues to use pinned WSS and the authoritative snapshot.
- The TV checked the 8,192-character message ceiling in `V2SecureServer.onMessage`, after Java-WebSocket had already assembled an incoming frame. The library's default draft allowed a much larger frame. The TV now configures its existing WebSocket draft with an 8,192-byte frame cap, while retaining the application-level message check. The focused test verifies the draft limit, malformed/unknown message rejection, oversized-message closure in the production wire handler, and another authenticated phone's continued heartbeat. The handler test does not open a TLS listener; fragmented aggregate messages and a persistently slow socket's library-level outbound queue remain separate resource risks.

The existing hub serializes broadcast and mutation. `WebSocket.send` enqueues frames rather than waiting for a peer to read, which explains why the deliberately slow application reader did not delay the other nine in this bounded loopback run. The library's outbound queue is unbounded and an indefinitely non-reading network peer could still accumulate frames. Moving broadcast outside the hub lock would need ordered, bounded delivery semantics; this follow-up does not make that speculative change. The 32 raw-socket, 16-join-per-invitation, and 30-upcoming limits remain unchanged.

Focused boundary tests cover 32 sockets and refusal of a 33rd with capacity recovery, 16 joins and refusal of the 17th until QR rotation, idle-socket cleanup without member revocation, malformed and oversized wire messages, and existing stale/duplicate/unauthorized command checks. Final focused JVM results: **62 passed, 1 opt-in soak skipped**, across socket, join-authority, playback, and queue classes. The sustained opt-in test separately passed **1/1**. Phone focused shared-session tests passed **27/27** and Flutter analysis found no issues. Build results and APK paths are recorded in `PROJECT_STATUS.md` once complete.

Remaining device verification: use the new APKs on actual phone/TV or the existing two emulators to observe long-outage automatic reconnect, Android TV process memory/CPU, a genuinely slow WSS client, and player/Stage behavior. Do not infer physical-network reliability from the loopback latency numbers.

Date: 2026-12-01. This report covers a JVM loopback WebSocket test of the production `V2SessionHub`, `V2JoinAuthority`, `TvSharedQueue`, and `TvSharedPlayback` handlers. The test uses isolated in-memory member and queue stores, synthetic karaoke metadata, and no real invitation, owner PIN, API key, or emulator data. The loopback transport is plain `ws://`; production TLS, Android lifecycle, Stage UI, player, and device performance were not exercised.

## Configured limits and likely bottlenecks

| Source | Existing limit | Meaning |
|---|---:|---|
| `V2SessionHub.opened` | 32 | Raw simultaneous socket peers, including unauthenticated sockets. This is a code ceiling, not a measured phone capacity. |
| `V2SessionHub.beginJoin` / `beginResume` | 16 each | Concurrent pending join or resume challenges. |
| `V2JoinAuthority.begin` / `issue` | 16 | Successful joins per invitation; rotating the QR permits later joins. |
| `TvSharedQueue` | 30 | Upcoming songs, in addition to the current song. |
| `TvSharedQueue` | 4,096 | Stored accepted queue command IDs per queue state. |

The hub serializes receive, mutation, and each broadcast while holding its monitor. Broadcast work scales with the number of connected sockets and could delay other commands on a slow device or socket. This is a **medium-priority performance risk**, not an observed failure at ten loopback clients. Competing phones using the same queue revision receive `stale_revision`; the phone must refresh/retry with the current TV snapshot. This is expected integrity protection, not a lost write. No production limit or behavior was changed.

## Measured results

The four capacity levels were separate fresh-session tests using the real QR challenge/proof, shared PIN, unique authenticated participant credentials, nickname updates, and authoritative snapshots. All valid initial joins succeeded: **50/50 across the seven new test scenarios**, with no failed valid join. One client was disconnected at each capacity level; remaining clients kept receiving snapshots.

| Test | Phones | Result |
|---|---:|---|
| Basic connection | 2 | PASS; 2/2 joined, survivor state correct. |
| Intermediate connection | 5 | PASS; 5/5 joined, survivor state correct. |
| Heavy connection | 8 | PASS; 8/8 joined, survivor state correct. |
| Target capacity | 10 | PASS; 10/10 joined, unique identities and nicknames. |
| Simultaneous requests | 10 | PASS; 50 logical adds, 31 accepted, 19 rejected as `queue_full`; 36 intermediate stale attempts were resolved by fresh-revision retries. |
| Queue synchronization | 10 | PASS; all ten requested the same final TV snapshot: one current song, 30 upcoming, matching revision and ownership. No duplicate entry IDs or video IDs in this unique-song fixture. |
| Concurrent add/reorder/remove | 5 | PASS; one of three same-revision operations committed initially, two stale operations retried, all five converged. |
| Reconnection | 10 | PASS; three disconnected together, missed an update, then 3/3 resumed and received the current snapshot. |
| Session/security isolation | 10 | PASS for expired invitation, forged resume proof, and foreign queue removal. Existing tests in the same suite also cover stale-session credentials, revoked credentials, duplicate messages, and stale commands. |
| Sustained ten-minute TV load | 10 | NOT RUN; this harness does not instantiate an Android TV app, secure WSS server, Compose Stage Mode, or YouTube player. A ten-minute JVM-only run would not establish TV CPU, memory, UI, or playback stability. |

Loopback broadcast arrival after accepted queue writes: **p50 2.65 ms, p95 7.21 ms** across all ten receivers. This measures test-host send-to-event arrival, including test thread scheduling; it is not a device or Wi-Fi latency. Three resume-to-authoritative-snapshot observations ranged **4.53–6.38 ms** on loopback. The suite took **6.084 seconds** of JUnit execution. No unexpected test errors occurred in the final run. Actual TV CPU, memory growth, active WSS throughput, UI responsiveness, overlay behavior, and player transitions were **not measured**.

## Security and integrity coverage

- New tests verify unique authenticated identities and TV member-record nicknames; the queue stores the authenticated requester and singer on every accepted item.
- A participant cannot remove another participant's request (`not_request_owner`). An expired QR and a forged resume proof were rejected without disturbing ten authenticated clients.
- Existing socket tests in the same run verify replay/duplicate rejection, stale revision rejection, revoked and invalid credentials, and old-session isolation. Six focused join-authority tests separately verify invitation expiry, rotation, PIN lockout/rate limiting, session-scoped nickname uniqueness, and distinct issued credentials. The 16-issued-per-invitation ceiling was read from source; it was not load-tested at its boundary.
- The fixture opens an in-memory authorized session directly. It does **not** test the TV-local Owner PIN, release activation gate, production TLS certificate pinning, on-device persistence, or the Flutter widget running on ten actual phones. The focused Flutter shared-session tests separately cover 26 client-side parsing, authority, and reconnection cases.

## Validation and next checks

Final focused commands:

```text
tv_app: .\gradlew.bat :app:testDebugUnitTest --tests com.koke.tv.V2SessionHubSocketTest --console=plain
tv_app: .\gradlew.bat :app:testDebugUnitTest --tests com.koke.tv.V2JoinAuthorityTest --console=plain
mobile_app: flutter test test/shared_session_test.dart --reporter expanded
```

Result: **17/17 TV socket tests, 6/6 join-authority tests, and 26/26 Flutter shared-session tests passed.** The first TV run exposed only a test-harness assertion that expected a queue broadcast after all requests hit the capacity limit; the harness was corrected and the final run passed. The initial sandboxed Flutter command stalled without output; it was stopped, then the same focused test passed with cache access.

Before claiming physical-device ten-phone reliability, run one authorized on-device test with ten phones on the target network and observe WSS/QR join, PIN/owner authorization, CPU and memory, queue/Stage responsiveness, and a bounded ten-minute workload. No APK was built or installed for this investigation, and no production source was changed.

Changed test infrastructure: `tv_app/app/src/test/java/com/koke/tv/V2SessionHubSocketTest.kt` only. This report and short project-status/changelog entries are documentation changes.
