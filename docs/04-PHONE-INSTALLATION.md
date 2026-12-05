# Install the Android phone app

The signed phone APK is produced at `mobile_app/build/app/outputs/flutter-apk/app-release.apk`. Build output is Git-ignored and is **not** part of a source clone. Obtain the APK through the [device-acceptance GitHub pre-release](https://github.com/EY-J/K-OKE/releases/tag/koke-2026.12.05-rc1) or build it with [release instructions](11-BUILD-RELEASE.md). The checked Phase 11F.1 artifact is version `1.0.0` (code 1), package `com.koke.mobile`, 72,351,860 bytes. Its owner-provided Platinum catalog is intentionally included.

## On a phone

1. Confirm Android 7.0/API 24 or newer and enough free storage. Matching the API level alone does not guarantee compatibility.
2. Transfer the trusted APK to the phone. Open it with the system package installer; if prompted, allow that file manager or browser to **install unknown apps**, then return to the installer.
3. Review the package label and permissions. Camera is used for scanning the TV QR; Internet is used for search and secure session communication.
4. Open K-OKE. Use **Connection** to scan the TV invitation and enter the TV's shared PIN; choose a singer nickname when prompted. See [connection guide](06-CONNECTION-GUIDE.md).

A phone can keep only one TV/session pairing. To join a different TV or a new session on the same TV, open Connection and tap **Unpair** first, even if the previous TV is offline.

For a development device, first identify the serial with `adb devices`, then run `adb -s <PHONE_SERIAL> install -r <APK_PATH>`. `-r` preserves app data when the installed and incoming APKs use a compatible signing identity. A production-signed APK cannot update a debug-signed build of the same package in place. Plan a separate test device or an explicit data migration; do not routinely uninstall or clear data.

## If installation fails

| Symptom | Check |
| --- | --- |
| Parse/incompatible-device error | Android version and APK ABI from [compatibility](03-COMPATIBILITY.md) |
| Update incompatible | Installed app may have a different signing certificate; preserve its data before any replacement decision |
| Installer blocked | The selected source app may need the Android “Install unknown apps” permission |
| App installs but cannot join | Use a fresh TV QR/PIN and the same reachable network; see [troubleshooting](08-TROUBLESHOOTING.md) |

The release APK and signature were checked locally. Installation, login, karaoke picture, and sound on a physical phone/TV pair remain separate acceptance tests.
