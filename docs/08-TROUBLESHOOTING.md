# Troubleshooting K-OKE

Start with the TV screen and the phone's **Connection** page. Keep QR contents, PINs, and saved pairing details private.

| Problem | What to try |
| --- | --- |
| QR will not scan | Use the current TV QR, allow the phone's camera, adjust distance or lighting, and choose **New Invitation** if the QR has expired. |
| PIN is rejected | Enter the current six-digit **guest PIN** shown on the TV. If **New Invitation** was selected, both the QR and guest PIN changed. |
| Phone says TV is unreachable | Check that the TV app is open and both devices use a local network that allows them to reach each other. Some guest Wi-Fi networks and VPNs block local connections. |
| Physical phone cannot reach a TV emulator | The emulator screen's `10.0.2.2:18766` QR works only for phone emulators. Run the [physical-phone emulator bridge](09-DEVELOPER-SETUP.md#physical-phone-to-tv-emulator-testing) on the laptop and scan its companion QR, which advertises the laptop Wi-Fi address and port 18767. Keep the relay running, allow only the scoped Windows Firewall rule, and check for guest-Wi-Fi client isolation. A physical TV instead uses its own LAN address on port 8766. |
| Paired phone disconnected | Use **Reconnect** in Connection while the same TV session is available. |
| Phone is paired with a different TV or an unconfirmed old session | Tap **Unpair** in Connection, confirm, then scan the new session's live QR and enter its guest PIN. After 24-hour expiry, the original TV can confirm expiration and the Phone removes that old pairing automatically. |
| Connected, but Add to queue or Remote is unavailable | Wait for the TV state to refresh. If the TV still shows a session or network error, check its Internet connection and reopen the TV app. |
| Song cannot be added | Try another karaoke search result. The TV checks availability and karaoke-related video information before adding a result. |
| Queue looks outdated | Let the connection refresh, then reopen Queue. If needed, reconnect to the same TV session. |
| Video does not play or has no sound | Check the TV's Internet and sound output, try the on-screen recovery controls, or choose another available karaoke video. A result may be unavailable in your region. |
| APK installation or update fails | Check Android version, free space, and whether the installed app has a different signing identity. Preserve saved app data before replacing an installation. |

See [compatibility](03-COMPATIBILITY.md), [Phone installation](04-PHONE-INSTALLATION.md), [TV installation](05-TV-INSTALLATION.md), and the [connection guide](06-CONNECTION-GUIDE.md) for more detail. Physical Xiaomi Mi TV Stick acceptance is still pending.
