# Icon mask and TV banner refinement

**Status:** Built and resource-verified on 2026-11-24. Installed launcher appearance is not yet verified.

## Cause and correction

The authoritative `mobile_app/assets/branding/K-OKE.png` is an RGB image with a black outer background. The previous generator placed those opaque black corner pixels on otherwise transparent adaptive layers and on the navy TV banner, producing a visible black square.

`tools/generate-branding.ps1` now makes an in-memory cutout from that unchanged master. It removes only near-black pixels connected to the image's outside border; the dark microphone and logo interior remain opaque. It uses this cutout for both apps' five legacy and five adaptive foreground icon densities and for the TV Leanback banner. The legacy icon places the visible logo at 76% of its canvas, and the adaptive foreground places it at 46% of its 108 dp layer. This keeps the rounded-square artwork inside the central safe circle while preserving its proportions and original colors. The navy adaptive background remains separate. The banner retains its 640×360 navy layout and separate wordmark, now without the black rectangle around the logo.

The original master's SHA-256 remains `B58BA8D8BE533E6F8B8EF3DD8DA9A01C12C6DF136E61A3FB04915E7A0CB69FE1`. There is no new replacement logo or dependency. Application source, pairing, authentication, queue, search, navigation, and playback were not changed.

## Changed files

- `tools/generate-branding.ps1` — border-connected background removal and safe-area scaling.
- `mobile_app/android/app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png` and `ic_launcher_foreground.png` — regenerated mobile legacy/adaptive assets.
- `tv_app/app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png` and `ic_launcher_foreground.png` — regenerated TV legacy/adaptive assets.
- `tv_app/app/src/main/res/drawable-nodpi/tv_banner.png` — regenerated banner without the black tile.
- `docs/87-OFFICIAL-BRANDING-INTEGRATION.md`, `README.md`, `PROJECT_STATUS.md`, `CHANGELOG.md` — current asset treatment and status.

The adaptive XML definitions and Android manifest references were inspected and remain unchanged. Both apps still reference `@mipmap/ic_launcher`; the TV application and Leanback activity still reference `@drawable/tv_banner`.

## Validation

| Check | Result |
| --- | --- |
| Master logo hash unchanged | PASS |
| 20 icon dimensions and alpha states; navy TV banner corner and 640×360 size | PASS |
| Circle-mask preview of adaptive foreground | PASS — entire rounded logo visible without a black box |
| Key-safe mobile debug build | PASS — `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` |
| Key-safe TV debug build with existing debug-only V2 write flag | PASS — `tv_app/app/build/outputs/apk/debug/app-debug.apk` |
| APK icon/banner references and 10 density PNGs per APK | PASS — inspected with Android `aapt` |
| Packaged foreground cutout corner alpha | PASS — transparent outside, opaque at center in both APKs |
| Packaged TV banner corner formerly inside the black tile | PASS — navy pixel in the built APK |
| Actual phone/TV launcher appearance | NOT TESTED — new APKs were not installed |

Android launchers choose their own circle, squircle, or rounded-square mask and may cache old icons until an app update or launcher refresh. The safe-area preview verifies the asset geometry; installed appearance on the Pixel emulator and physical Android TV remains a separate visual check.
