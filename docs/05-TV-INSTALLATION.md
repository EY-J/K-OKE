# Install the Android TV app

The signed TV APK is produced at `tv_app/app/build/outputs/apk/release/app-release.apk`. It is Git-ignored and is not included in a source clone. The checked Phase 11E artifact is version `0.5.0` (code 1), package `com.koke.tv`, 7,354,236 bytes. See [release build and verification](11-BUILD-RELEASE.md).

## Install and launch

1. Confirm the device runs Android TV/Google TV with Android 6.0/API 23 or newer and supports the Leanback launcher. A generic Android box or matching API level alone is not sufficient evidence of compatibility.
2. Connect the TV to a network that permits direct phone-to-TV traffic. YouTube playback also needs Internet.
3. Transfer the trusted APK through your chosen device-management or sideloading method. Allow installation from that source if Android prompts. Open **K-OKE** from the TV launcher.
4. On first use, follow the TV-local owner PIN setup. The owner PIN is separate from the six-digit shared pairing PIN and protects privileged administration. On a genuinely fresh installation, the TV automatically opens its V2 session and displays a QR invitation and shared PIN once secure listener, API configuration and durable state checks pass. Use [the connection guide](06-CONNECTION-GUIDE.md) for phones.
5. Guests can join and submit eligible songs without an Owner Activation step. The TV independently checks each submitted video. An intentionally ended session still requires the TV-local Owner PIN to reopen; corrupted persisted state does not auto-open.

**Acceptance limit:** The Phase 11E signed APK has not passed physical-device pairing, video and audio verification. Do not treat the successful build as hardware acceptance.

For an authorized development device, identify its serial and role with `adb devices` and device details, then run `adb -s <TV_SERIAL> install -r <APK_PATH>`. A release-signed APK cannot replace a debug-signed APK of the same package in place. Protect existing TV owner enrollment, participant credentials and queue data before making an installation decision; do not clear data as a routine fix.

## Xiaomi Mi TV Stick transfer with Send files to TV

1. Confirm the stick uses Android TV, has enough storage, and can reach the phone on the same local Wi-Fi. First verify the TV APK checksum against the release's `SHA256SUMS.txt` on the device used to download it.
2. Install [Send files to TV by Yablio](https://play.google.com/store/apps/details?id=com.yablio.sendfilestotv) from Google Play on the stick and the sending Android phone. Open **Receive** on the stick, then **Send** on the phone and select `K-OKE-TV-0.5.0.apk` and the stick. If the transfer app cannot browse the APK, use a file manager's Share action.
3. Open the received APK on the stick using Send files to TV or a file manager. If Android requests permission, allow **Install unknown apps** for the app that opens the APK, then return to the installer. Settings names vary by Android TV version.
4. Confirm the app label/package and install. Launch K-OKE from the TV launcher. If an existing K-OKE installation has a different signing certificate, Android will reject the update; preserve its data and choose a deliberate migration or test device instead of clearing data.

The transfer app only moves the file. The TV and phone still need direct local-network communication for K-OKE pairing; emulator-only `10.0.2.2` and ADB forwards do not apply to a physical stick.

## Common installation problems

- **No TV launcher entry:** Verify the device has Android TV Leanback support and the APK was installed for the right user/profile.
- **Install/update rejected:** Check Android version, free storage, ABI and signing-certificate compatibility.
- **QR unavailable:** Confirm the TV has an active Wi-Fi/Ethernet address and the secure listener started. A loopback or VPN-only address is not a usable physical-device invitation.
- **Phones cannot join:** Check local network isolation, TCP 8766, certificate identity and the fresh QR/PIN. See [troubleshooting](08-TROUBLESHOOTING.md).
- **Video fails:** Check TV Internet and YouTube availability; use the existing Stage recovery controls when offered.

Physical-device pairing, D-pad navigation, video and audio still need acceptance on the intended TV hardware.
