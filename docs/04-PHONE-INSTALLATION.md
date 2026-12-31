# Install K-OKE on an Android phone

For controlled manual testing with the December 31 local candidate, use `releases/2026-12-31/K-OKE-Phone-v1.0.12.apk` and the accompanying local installation guide. Install over an existing compatible Release copy to preserve its data. Allow time for the first Songbook v7 upgrade, then confirm the All count is 52,601 and search works offline.

The Phone app requires **Android 7.0 or newer**. Download the [K-OKE Phone 1.0.11 APK](https://github.com/EY-J/K-OKE/releases/download/koke-2026.12.25-rc2/K-OKE-PHONE-1.0.11.apk) from the [device-acceptance pre-release](https://github.com/EY-J/K-OKE/releases/tag/koke-2026.12.25-rc2). The TV APK is a different file and will not replace the Phone app.

## Install

1. Download the Phone APK to your Android phone from the linked release.
2. Open the downloaded file with your phone's file manager or browser.
3. If Android asks, allow that app to **install unknown apps**, then return to the installer.
4. Review the K-OKE app name and permissions, and tap **Install**.
5. Open K-OKE. Camera permission is needed when you scan the TV QR code.

Before connecting, install and open the [TV app](05-TV-INSTALLATION.md) on an Android TV or Google TV device. Then follow the [connection guide](06-CONNECTION-GUIDE.md). If asked, choose a singer nickname for your phone.

## If installation or updating fails

- Check that the phone runs Android 7.0 or newer and has enough free space.
- If installation from the browser or file manager is blocked, allow **Install unknown apps** for that specific app in Android settings.
- If Android rejects an update, the installed app may have a different signing identity. Do not clear its data or uninstall it without deciding how to preserve your saved pairing, favorites, and other local data.
- If the app installs but cannot connect, check the live TV QR/PIN and network using [troubleshooting](08-TROUBLESHOOTING.md).

The download is a pre-release candidate. Physical phone-and-TV acceptance is still pending. The source checkout may contain changes that are newer than this APK. For help, see the [Privacy Policy](KOKE-PRIVACY-POLICY.md) or email [ajleal27@gmail.com](mailto:ajleal27@gmail.com).
