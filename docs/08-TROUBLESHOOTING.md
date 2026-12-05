# Troubleshooting

Start by checking the TV's screen and the phone's Connection status. Avoid sharing QR payloads, PINs, API keys, participant credentials, or private signing data in bug reports.

| Symptom | Likely check or next action |
| --- | --- |
| QR will not scan | Use the current TV invitation; give the phone Camera permission, improve lighting/distance, and rotate the invitation if it expired. A copied historical screenshot is not a live invitation. |
| Incorrect or expired PIN | The shared **six-digit** PIN is distinct from the TV owner's **8–12 digit** administrative PIN. Read the current PIN on the TV and retry the current QR. |
| Phone cannot reach TV | On emulators, run `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\connect-emulator-session.ps1` from the repository root, then use the current TV QR/PIN. The phone reaches host `10.0.2.2:18766`; ADB must forward to the TV listener on `8766`. The forward may disappear after ADB/emulator restarts; the optional monitor is documented in [tools/README.md](../tools/README.md). On physical devices, use a LAN permitting direct TCP 8766 and local discovery; check guest-network isolation. Never disable certificate pinning. |
| Certificate warning or revoked credential | Do not bypass pinning. Confirm the QR came from the intended TV; use a fresh join after a legitimate session/TV identity change. A revoked phone must be reauthorized through the TV flow. |
| Paired but disconnected | Use Connection's **Reconnect** with the saved pairing. If the TV opened a different session, use its new QR/PIN. Reconnect does not revive an expired invitation. |
| Connected but Add/Remote unavailable | Wait for the first authoritative snapshot. Current Phase 11E TV source auto-activates a genuinely fresh ready session and independently verifies each new video; inspect TV readiness or rejection details if controls remain gated. Never bypass authority or video verification. |
| Queue looks old or command says stale revision | Allow a fresh TV snapshot after reconnect. Both queue and playback have independent revisions; retry from the current TV state rather than repeatedly sending the old command. |
| Search has no karaoke result | Try the actual title and artist, verify Internet and YouTube Data API restrictions/quota, and remember that Songbook/Discover entries are search hints rather than guaranteed videos. |
| Video is unavailable, private or silent | The TV IFrame/player or video may reject playback. Use displayed recovery controls; check TV Internet, regional/embed availability and physical audio output. Do not infer audible sound from a state label alone. |
| APK will not update | Compare package, Android version, ABI and signing identity. A release-signed APK cannot update a differently signed debug installation in place. Protect app data before any migration. |

For development-only emulator routing, see [connection reliability](104-V2-CONNECTION-RELIABILITY.md). For release signing and API restrictions, see [build release](11-BUILD-RELEASE.md). If a defect persists, record app versions, device roles/models, time, affected action and a short **redacted** log excerpt. Do not clear application data as a routine diagnostic step.
