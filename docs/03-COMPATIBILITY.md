# Compatibility and requirements

The values below come from the checked release APKs and current manifests/build files. They are configured limits, **not** a guarantee that every device meeting them works.

| Requirement | Phone APK | TV APK |
| --- | --- | --- |
| Package | `com.koke.mobile` | `com.koke.tv` |
| Minimum Android | 7.0 / API 24 | 6.0 / API 23 |
| Target SDK | API 36 | API 36 |
| Compile SDK | API 37 | API 37 |
| Native-code ABIs in checked APK | `arm64-v8a`, `armeabi-v7a`, `x86_64` | `arm64-v8a`, `armeabi-v7a`, `x86`, `x86_64` |
| Launcher | Android phone launcher | Android TV Leanback launcher and banner |

The TV manifest requires `android.software.leanback`, does not require a touchscreen, and fixes the Activity to landscape. The phone manifest does not fix an orientation; portrait is the primary layout and selected landscape/narrow-width cases have widget-test coverage. Both apps require Internet; the phone requests Camera for QR scanning and the TV requests network-state access. Both disable cleartext traffic in their main manifests.

## Network and external services

- Phone and TV need a network path to the TV's V2 WSS listener on TCP **8766**. A physical TV advertises on Wi-Fi/Ethernet for discovery; client isolation, VPNs, or blocked mDNS/direct traffic can prevent joining or reconnecting.
- An Android emulator pair uses a **development-only** ADB host bridge, `tcp:18766` to the TV's `tcp:8766`. Physical devices do not use this bridge.
- YouTube search and the official TV IFrame player need working Internet access. Search requires restricted YouTube Data API keys for the installed Android package and signing certificate. Network access and an accepted queue command do not guarantee a video will play.
- The phone's offline Songbook remains browsable without online search; live karaoke search, dynamic online Discover data, and TV video playback require their services.

## Tested versus pending

The project has focused emulator and JVM/widget tests, and signed APKs exist. Physical Android TV stick, phone pairing, display, sound, Wi-Fi roaming, and long-session behavior still need acceptance on the intended hardware. iOS V2 is not implemented or verified. See [current status](../PROJECT_STATUS.md).
