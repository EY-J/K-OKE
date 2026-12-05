# K-OKE

**Your Karaoke Experience Starts Here.**

## About K-OKE

K-OKE brings karaoke to your Android phone and TV. Open the TV app, connect phones, find songs, and sing together while everyone sees the same shared queue. The TV plays the video; each phone can help choose songs and control the session.

## Features

- Connect with a live TV QR invitation and a separate six-digit guest PIN.
- Browse the offline numbered Songbook, use Discover Songs, or search for a karaoke version.
- Add songs to one shared queue and see updates across connected phones.
- Let several phones participate, each with its own singer nickname.
- Use the Phone Remote to play, pause, seek, replay, skip, or stop.
- Reconnect a previously paired phone to the same TV session.
- Let the TV start the first song and move to the next queued song when playback ends.

Songbook entries help you find songs; they are not bundled music or guaranteed playable videos. Video availability depends on YouTube and your location.

## How It Works

1. Open K-OKE on the TV. It shows a live QR code and guest PIN.
2. Open K-OKE on your Android phone.
3. Tap **Connection**, scan the TV QR code, and enter the PIN shown on the TV.
4. Browse the Songbook, Discover Songs, or search for a song.
5. Choose a karaoke result and add it to the shared queue.
6. Enjoy karaoke together on the TV.

A phone paired with another TV or an older session must use **Unpair** in Connection before joining a different TV or session.

## Compatibility

The Phone app requires **Android 7.0 or newer**. The TV app requires an **Android TV or Google TV device running Android 6.0 or newer**. Both devices need Internet and a local network that allows them to communicate. iPhone and iPad are not supported.

These are device requirements, not a guarantee for every model. Physical Xiaomi Mi TV Stick pairing, picture, and sound are still awaiting acceptance testing. See [compatibility details](docs/03-COMPATIBILITY.md).

## Download K-OKE

The current downloads are **device-acceptance pre-release candidates**. Physical-device testing is still pending.

| Install on | Download |
| --- | --- |
| Android phone | [K-OKE Phone 1.0.0 APK](https://github.com/EY-J/K-OKE/releases/download/koke-2026.12.05-rc1/K-OKE-PHONE-1.0.0.apk) |
| Android TV or Google TV | [K-OKE TV 0.5.0 APK](https://github.com/EY-J/K-OKE/releases/download/koke-2026.12.05-rc1/K-OKE-TV-0.5.0.apk) |

Both files and their [SHA-256 checksums](https://github.com/EY-J/K-OKE/releases/download/koke-2026.12.05-rc1/SHA256SUMS.txt) are on the [GitHub release page](https://github.com/EY-J/K-OKE/releases/tag/koke-2026.12.05-rc1). Download the Phone APK for your phone and the TV APK for your TV; they are different apps.

## Installation Guide

**Phone:** Download the Phone APK, open it on your Android phone, allow installation from the app that opened the file if Android asks, then launch K-OKE. See the [phone installation guide](docs/04-PHONE-INSTALLATION.md).

**TV:** Download the TV APK, transfer it to the Android TV or compatible TV stick, allow installation from the file-opening app if asked, then launch K-OKE from the TV launcher. See the [TV installation guide](docs/05-TV-INSTALLATION.md).

**Xiaomi Mi TV Stick:** Install **Send files to TV** on both the stick and a sending Android phone. Select **Receive** on the stick, send the verified TV APK from the phone, then open the received file on the stick and approve Android's installation prompt. The [TV guide](docs/05-TV-INSTALLATION.md#xiaomi-mi-tv-stick) has the full steps. Physical-device acceptance is still pending.

If Android says an existing K-OKE app cannot be updated, it may have been signed differently. Protect its saved data before replacing it; do not clear app data as a routine fix.

## Connecting Your Phone

On the TV, leave the live QR code and six-digit guest PIN visible. On the phone, open **Connection → Scan TV QR**, scan the code, enter the displayed PIN, and set your singer nickname if prompted. The QR invitation lasts **10 minutes**; choose **New Invitation** on the TV if it expires. Other phones can join using the current invitation and PIN. A previously paired phone can use **Reconnect** for the same session. See the [connection guide](docs/06-CONNECTION-GUIDE.md).

## Frequently Asked Questions

**Can more than one phone join?** Yes. Each phone scans the current TV invitation and enters the guest PIN. All joined phones see the TV's shared queue.

**How do I reconnect?** Open **Connection** and tap **Reconnect** if the same TV session is still available. If the TV opened a new session, use **Unpair** first, then scan its current QR.

**How do I switch to another TV?** Open **Connection**, choose **Unpair**, and confirm. Then scan the other TV's live QR code.

**What does Unpair do?** It removes this phone's saved pairing. It does not clear the TV's queue or disconnect other phones.

**Why can't my phone connect?** Check that both devices are on a network where they can reach each other, use the TV's current QR and PIN, and try **Reconnect** for an existing pairing. See [troubleshooting](docs/08-TROUBLESHOOTING.md).

## Support

Start with the [documentation index](docs/README.md), [installation guides](docs/README.md), [connection guide](docs/06-CONNECTION-GUIDE.md), [user guide](docs/07-USER-GUIDE.md), and [troubleshooting](docs/08-TROUBLESHOOTING.md). No separate support contact has been published.
