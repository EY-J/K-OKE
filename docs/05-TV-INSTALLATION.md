# Install K-OKE on Android TV

For controlled manual testing with the December 31 local candidate, use `releases/2026-12-31/K-OKE-TV-v0.5.9.apk` and the accompanying local installation guide. Install over an existing compatible Release copy. During acceptance, verify the TV stays on past its normal screen timeout while playing, and confirm picture and audio on the target device.

The TV app requires an **Android TV or Google TV device running Android 6.0 or newer**. Download the [K-OKE TV 0.5.8 APK](https://github.com/EY-J/K-OKE/releases/download/koke-2026.12.25-rc1/K-OKE-TV-0.5.8.apk) from the [device-acceptance pre-release](https://github.com/EY-J/K-OKE/releases/tag/koke-2026.12.25-rc1). The Phone APK is a different file.

## Install and open

1. Connect the TV to the Internet and to a local network your phone can also use.
2. Download the TV APK on another device and transfer it to the TV using a file-transfer app, USB drive, or another method your TV supports.
3. Open the transferred APK on the TV. If Android asks, allow **Install unknown apps** for the app opening the file, then return to the installer.
4. Install and open **K-OKE** from the TV launcher.
5. The TV opens a session automatically and displays a live QR invitation and six-digit shared PIN. Use the [connection guide](06-CONNECTION-GUIDE.md) to join from a phone.

Guests can add eligible songs without an Owner PIN or separate activation step. The QR refreshes automatically after 10 minutes; **New Invitation** refreshes both the QR and shared PIN without disconnecting paired phones. After 24 hours without karaoke activity, the TV opens a fresh session automatically. If a healthy session was intentionally closed, use **Open Shared Session** on the TV to start a new one.

## Xiaomi Mi TV Stick

A Xiaomi Mi TV Stick is a possible Android TV target, but **physical-device acceptance has not been completed**. To transfer the APK with Send files to TV:

1. Install **Send files to TV** on the stick and on the Android phone that will send the file.
2. Download the TV APK from the release page to the sending phone.
3. Open Send files to TV on both devices. Choose **Receive** on the stick, then **Send** on the phone. Select the TV APK and the stick.
4. On the stick, open the received file using Send files to TV or a file manager. Allow installation from that app if Android asks, then install K-OKE.
5. Open K-OKE from the stick's app list and leave its current QR and guest PIN visible for pairing.

The transfer app only moves the APK. The phone and TV still need a local network that allows them to communicate. If the app will not update an existing K-OKE installation, protect the existing app data before making a replacement decision.

See [compatibility](03-COMPATIBILITY.md) and [troubleshooting](08-TROUBLESHOOTING.md) for common problems. For help, see the [Privacy Policy](KOKE-PRIVACY-POLICY.md) or email [ajleal27@gmail.com](mailto:ajleal27@gmail.com).
