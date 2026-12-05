# Connect phones to the TV

The TV hosts one V2 shared session. Each phone joins with the TV's **current** QR invitation and separate six-digit shared PIN. The QR lasts ten minutes; choosing **New Invitation** invalidates the previous QR. Scanning or reconnecting does not extend that invitation.

```mermaid
sequenceDiagram
    participant Owner as TV owner
    participant TV as Android TV
    participant Phone as Android phone
    TV->>TV: Auto-open genuinely fresh session and prepare pinned WSS
    TV-->>Owner: Show current QR and six-digit shared PIN
    Phone->>TV: Scan QR and verify pinned TV certificate
    Phone->>TV: Submit shared PIN over authenticated WSS join
    TV-->>Phone: Issue individual participant credential and snapshot
    Phone->>TV: Secure reconnect later with saved credential
    TV-->>Phone: Fresh authoritative snapshot
```

## First phone

1. Launch K-OKE on the TV. A genuinely fresh TV automatically opens its session; the Join screen shows the current QR and shared PIN when pinned WSS is ready. An intentionally ended session requires the TV owner to reopen it with the administrative Owner PIN. The Owner PIN is **not** the shared pairing PIN.
2. Launch K-OKE on the phone, open **Connection**, and tap **Scan TV QR**. Grant camera permission when Android asks. Scan the *live* QR shown by this TV.
3. Enter the six-digit shared PIN shown on the TV when prompted. The phone verifies the TV certificate before joining over encrypted WSS. Do not copy a QR payload or PIN into public logs or screenshots.
4. Set or confirm the singer nickname in Connection. The TV associates it with the authenticated paired phone; later queue requests use that nickname. Existing queued songs retain the name recorded when added.
5. Wait for connected status and a TV-authored queue/playback snapshot. Add and Remote become available only when the TV reports its authoritative ready mode. If readiness is unavailable, check the TV's restricted API key, secure listener, and local storage; do not bypass verification.

## Additional phones and shared queue

Repeat the phone steps for each guest while the invitation is valid. Each phone receives its own credential. The TV's **Manage Phones** screen can show paired devices, including offline ones, and revoke access after confirmation and Owner PIN authorization. A revoked phone cannot continue submitting shared commands.

Once shared playback is ready, any authenticated participant may search for karaoke versions and request eligible results without per-song owner approval. The TV independently checks the submitted video ID, availability, title, channel and revocation before committing each queue request. Every phone receives the same authoritative current song and upcoming queue; the TV advances songs and plays video. A phone can remove its own pending request and use the controls permitted by the current session. See [user guide](07-USER-GUIDE.md).

## Reconnect

A previously paired phone can use its saved individual credential through **Reconnect**. It must still verify the TV certificate and receive a fresh authoritative snapshot. Reconnect does not reuse an expired QR or extend its lifetime. A phone can hold only one TV/session pairing, even while offline or after its saved session ends or expires. To join another TV or a new session on the same TV, first tap **Unpair** in Connection, then scan that session's current QR. An unreadable saved pairing also requires explicit Unpair; the app does not silently delete it. Physical devices need a reachable local network; emulators use a separate development-only ADB bridge.
