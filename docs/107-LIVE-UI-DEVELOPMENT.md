# Live UI development

Use one dedicated Android Debug target per app. Keep the device or emulator running across edits. Install the Debug APK once on each compatible target, then leave Flutter attached to Phone and Android Studio running against TV.

## Check your targets first

The Phone app uses Flutter. The TV uses Kotlin and [Jetpack Compose](../tv_app/app/src/main/java/com/koke/tv/MainActivity.kt) for its screens. Stage Mode hosts the official YouTube IFrame player inside an [Android WebView](../tv_app/app/src/main/java/com/koke/tv/YouTubeWebPlayer.kt), displayed through Compose's `AndroidView`. The player HTML is a packaged asset. There is no separate XML-based screen workflow.

The existing Debug and Release builds share `com.koke.mobile` and `com.koke.tv` but use different signers. Use a device where the intended package is absent, or where it already has a compatible Debug install. Package data stays on the device where it was created. A new Debug target will have its own consent, pairing, and app data. An in-place update to a compatible Debug install keeps its data. Normal session expiration still applies.

Run these commands from the repository root in PowerShell. Set the two variables from the actual ADB list. Select the TV by its TV model and the phone by its handset model. For an emulator, confirm its AVD name with `adb -s SERIAL shell getprop ro.boot.qemu.avd_name`.

```powershell
$adb = Join-Path $env:ANDROID_HOME 'platform-tools/adb.exe'
& $adb devices -l
$phone = 'PHONE_SERIAL'
$tv = 'TV_SERIAL'

.\tools\live-ui.ps1 -App Phone -DeviceId $phone
.\tools\live-ui.ps1 -App TV -DeviceId $tv
```

The checks are read-only. If the device already holds a Release app, use a different approved target. Keep the existing Release app, signing identity, and data in place. Android Studio may offer to uninstall an incompatible app during Run. Cancel that prompt.

For this checkout, use the existing Flutter SDK, Android SDK, JDK and caches documented in the [project handoff](105-CHATGPT-PROJECT-CONTEXT.md). Use Android Studio compatible with the project's Android Gradle plugin. TV Live Edit requires Android 11 (API 30) or newer. Android Studio Apply Changes requires Android 8.0 (API 26) or newer and a debug build.

## Phone setup and daily use

For an offline layout preview, build the initial Debug APK from the Phone project. Its search and discovery surfaces can still show local or unavailable states. To test actual YouTube search, use the existing key-safe script instead and attach with the same ignored configuration.

```powershell
# Prepare the offline UI APK once, or after a native or asset change.
Push-Location .\mobile_app
flutter build apk --debug
Pop-Location

# Alternative for authorized YouTube search, from the repository root.
# .\tools\build-mobile-with-youtube.ps1

.\tools\live-ui.ps1 -App Phone -DeviceId $phone -Action InstallDebug `
    -ApkPath .\mobile_app\build\app\outputs\flutter-apk\app-debug.apk
.\tools\live-ui.ps1 -App Phone -DeviceId $phone -Action AttachPhone
```

For an existing key-configured Debug installation, use this PowerShell command from the repository root.

```powershell
.\tools\live-ui.ps1 -App Phone -Action AttachPhone -UsePhoneYouTubeConfig
```

The helper selects the running, authorized Phone AVD named TEST. Pass `-DeviceId` explicitly for another approved Phone target. It allows up to 20 seconds for automatic attachment, then uses the current K-OKE process's Dart VM Service announcement for a direct connection if needed. The attach action leaves the installed APK and its data in place. The terminal shows attach and reload status. Use the separate Logcat command below for app logs.

Live YouTube calls require the existing API restrictions to authorize the Debug signer. The helper passes the existing ignored configuration file to Flutter.

Keep the attach terminal open. Edit and save a Dart file, then press lowercase **r** for Hot Reload. It updates eligible Dart code and keeps the current widget state. Press uppercase **R** for Hot Restart after changes to startup code, initializers, or state that must be recreated. Hot Restart runs Dart startup again and can reconnect the session using saved credentials. Press **d** to detach while leaving the app running. Run the attach command again to rejoin the session. A device that already has the current Debug APK can start with AttachPhone directly.

Use this workflow in place of `flutter run` on a data-bearing K-OKE device. This checkout's Flutter tool can retry a failed install by uninstalling the old package. The helper uses `adb install -r` only for the explicit install step, checks the existing certificate for an update, and uses `flutter attach` for the live session.

## TV setup and daily use

1. Open `tv_app` as an Android Studio project. Set the existing JDK and Android SDK and sync Gradle.
2. Use the `app` run configuration and the `debug` build variant. Select one compatible TV target after the read-only check above. If it already has a Debug app, verify that your current Debug APK can update it by passing `-ApkPath` to the read-only check.
3. Under **Settings → Editor → Live Edit**, enable Live Edit. Manual mode makes it easy to save several small edits before applying them.
4. Run the Debug app from Android Studio once to establish the Live Edit session. For small changes inside existing Compose function bodies, save and trigger Live Edit using the IDE action or **Ctrl+'** in current Android Studio versions on Windows. Watch the Live Edit indicator and keep the TV target running. The first live edit in a file can reset in-memory state.
5. When Live Edit cannot apply an edit, switch to Apply Changes. Apply Code Changes handles supported code changes. Apply Changes and Restart Activity also recreates the activity and can apply certain resource changes. Restart the app before switching from an active Live Edit session to Apply Changes. Use **Run** when the IDE reports that a change requires redeployment. TV activity recreation or process restart can interrupt the current video or socket even though stored data remains.

For a one-time TV Debug APK with the existing YouTube configuration, use the existing build helper from the repository root. The optional guarded install command explicitly verifies the APK before deploying it.

```powershell
.\tools\build-tv-with-youtube.ps1
.\tools\live-ui.ps1 -App TV -DeviceId $tv -Action InstallDebug `
    -ApkPath .\tv_app\app\build\outputs\apk\debug\app-debug.apk

# Open the installed Debug app from the terminal when you only need to view it.
& $adb -s $tv shell am start -n com.koke.tv/.MainActivity
```

Use Android Studio **Run** on that target to start the IDE Live Edit session.

If you need live TV pairing or verification while running from Android Studio, start a fresh Studio process with the existing `YOUTUBE_TV_API_KEY` environment value from the ignored TV file. A Studio process that is already open will keep its previous environment. Save and close its windows normally before launching it this way.

```powershell
$studio = 'C:/Program Files/Android/Android Studio/bin/studio64.exe'
$project = (Resolve-Path .\tv_app).Path
$previousTvKey = $env:YOUTUBE_TV_API_KEY
try {
    $env:YOUTUBE_TV_API_KEY = (Get-Content .\tv_app\.env.youtube-tv.txt -Raw).Trim()
    Start-Process -FilePath $studio -ArgumentList ('"' + $project + '"')
} finally {
    $env:YOUTUBE_TV_API_KEY = $previousTvKey
}
```

Keep the default TV debug shared-write setting. The usual TV readiness and verification gates remain in effect. The matching Debug identity must already be permitted by the existing API restrictions for live calls. Without the key, TV UI work can use the legal and unavailable states, while normal session readiness and YouTube verification depend on the configured key.

## What needs a restart?

| Change | Smallest suitable update |
| --- | --- |
| Phone widget layout, styles using existing assets, and most Dart UI edits | Flutter Hot Reload |
| Phone startup, state initialization, or a Dart edit that Hot Reload rejects | Flutter Hot Restart |
| Phone fonts, asset bundle declarations, native code, manifest, or dependency changes | Build a Debug APK, use the guarded install, and reattach |
| TV modifiers, text, styling, or layout within an existing Compose function | Live Edit on a compatible Debug TV, followed by a visual check |
| TV changes outside the supported Live Edit scope | Try Apply Code Changes or Apply Changes and Restart Activity when offered. Apply Changes builds a Debug APK internally and applies supported changes incrementally. |
| TV manifest, dependency, packaged WebView HTML or player JS changes | Build and run Debug again to update the asset bundle and recreate the player. Use an idle test session for player changes. |

## Pair and diagnose

Keep both terminals or IDE sessions open. Ordinary Phone UI hot reload and TV Compose updates are useful without pairing for many screens. For a paired test, use the normal current TV QR and PIN. An Android emulator bridge uses host port 18766 and TV port 8766. Each host port has one forward. Check the existing owner before using the helper. It refuses to replace a conflicting route.

```powershell
& $adb forward --list
.\tools\connect-emulator-session.ps1 -TvSerial $tv
```

Only run the bridge helper for an emulator TV with its session open. If the existing port belongs to another TV, leave that route in place until you deliberately select a different test setup. Physical devices use their normal local network route and do not need the ADB emulator forward.

For Phone, watch the Flutter attach terminal for reload errors and use Flutter DevTools locally for widget inspection. For TV, use Android Studio Logcat filtered to `package:com.koke.tv`. From PowerShell, you can filter either running app by process ID.

```powershell
$phoneProcessId = (& $adb -s $phone shell pidof com.koke.mobile).Trim()
& $adb -s $phone logcat "--pid=$phoneProcessId"

# In a second terminal after setting $adb and $tv as above.
$tvProcessId = (& $adb -s $tv shell pidof com.koke.tv).Trim()
& $adb -s $tv logcat "--pid=$tvProcessId"
```

Refresh the PID after a restart. If the Device Manager or terminal loses the device, recheck `adb devices -l` and reattach to the running Debug app. For TV, inspect the Live Edit indicator and Android Studio's Build output. Keep VM service URLs, pairing information, API configuration, and unredacted logs local.

Official references are [Flutter Hot Reload and Hot Restart](https://docs.flutter.dev/tools/hot-reload), [Flutter attach](https://docs.flutter.dev/add-to-app/debugging), [Compose Live Edit](https://developer.android.com/develop/ui/compose/tooling/iterative-development), and [Android Studio Apply Changes](https://developer.android.com/studio/run#apply-changes).
