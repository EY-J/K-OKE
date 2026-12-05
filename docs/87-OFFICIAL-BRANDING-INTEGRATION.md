# Official K-OKE branding integration

**Update:** The original opaque black outer background has since been removed from generated icon and banner derivatives. The master remains unchanged. See [the icon refinement](88-ICON-MASK-AND-TV-BANNER-REFINEMENT.md) for the current asset treatment.

**Status:** Built and resource-verified on 2026-11-24; launcher appearance on installed devices remains unverified.

The unchanged supplied `K-OKE.png` is stored once as the authoritative artwork at `mobile_app/assets/branding/K-OKE.png`. Its SHA-256 is `B58BA8D8BE533E6F8B8EF3DD8DA9A01C12C6DF136E61A3FB04915E7A0CB69FE1`, matching the supplied file. The mobile Home header displays this asset beside the existing wordmark and no longer shows the technical join-state label. Connection state remains available in the Connection screen.

`tools/generate-branding.ps1` deterministically creates five legacy icon densities and five padded adaptive foreground densities for each Android app. Adaptive icons use a dark-navy background resource. The foreground places the unmodified square logo in the central safe area; legacy icons retain its aspect ratio. The TV's old gradient-only banner was replaced by a 640×360 `drawable-nodpi` banner with the original square logo beside a separate K-OKE wordmark on navy, without stretching the artwork.

The TV manifest now references `@mipmap/ic_launcher` and `@drawable/tv_banner` on the application, with the banner also attached to its Leanback launcher activity. Android package inspection of the built TV APK reports `res/drawable-nodpi-v4/tv_banner.png` as the application and Leanback banner, and reports `res/mipmap-anydpi-v26/ic_launcher.xml` as the icon. The mobile APK reports the same adaptive icon resource path. The Android build packaged all density-specific legacy and foreground icons.

## Changed files

- `mobile_app/assets/branding/K-OKE.png` — exact original master artwork.
- `tools/generate-branding.ps1` — reproducible Android icon and TV banner generation.
- `mobile_app/lib/main.dart`, `mobile_app/pubspec.yaml`, `mobile_app/test/widget_test.dart` — Home logo, Flutter asset declaration, and focused header coverage.
- `mobile_app/android/app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher*.png` plus `mipmap-anydpi-v26/ic_launcher.xml` and `values/branding_colors.xml` — mobile legacy and adaptive icons.
- `tv_app/app/src/main/AndroidManifest.xml`, matching TV mipmap and adaptive resources, `values/branding_colors.xml`, and `drawable-nodpi/tv_banner.png` — TV launcher identity.
- `tv_app/app/src/main/res/drawable/tv_banner.xml` — removed gradient-only banner.
- `README.md`, `PROJECT_STATUS.md`, `CHANGELOG.md` — setup and status notes.

The generated PNG filenames are `ic_launcher.png` and `ic_launcher_foreground.png` in each of these ten exact directories:

- `mobile_app/android/app/src/main/res/mipmap-mdpi/`
- `mobile_app/android/app/src/main/res/mipmap-hdpi/`
- `mobile_app/android/app/src/main/res/mipmap-xhdpi/`
- `mobile_app/android/app/src/main/res/mipmap-xxhdpi/`
- `mobile_app/android/app/src/main/res/mipmap-xxxhdpi/`
- `tv_app/app/src/main/res/mipmap-mdpi/`
- `tv_app/app/src/main/res/mipmap-hdpi/`
- `tv_app/app/src/main/res/mipmap-xhdpi/`
- `tv_app/app/src/main/res/mipmap-xxhdpi/`
- `tv_app/app/src/main/res/mipmap-xxxhdpi/`

## Validation

| Check | Result |
| --- | --- |
| Original master byte-for-byte copy | PASS — SHA-256 matched |
| Generated dimensions | PASS — 20 icon PNGs and 640×360 banner |
| Focused Flutter Home tests | PASS — 4 tests, including joined-state header |
| Flutter analysis | PASS — no issues |
| Key-safe mobile debug build | PASS — `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` |
| Key-safe TV debug build with existing debug-only V2 write flag | PASS — `tv_app/app/build/outputs/apk/debug/app-debug.apk` |
| Packaged Android icon and Leanback banner references | PASS — verified with Android `aapt dump badging` |
| Installed launcher appearance on phone and TV | NOT TESTED — APKs not installed |

No pairing, authentication, playback, queue, search, or TV application logic was changed. iOS launcher branding was outside this Android-focused request.
