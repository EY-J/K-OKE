# Global mobile color system: Soft Midnight Navy and Ice Blue

Date: 2026-11-26

## Implementation

The mobile app's existing `KokeColors` theme extension now owns the approved Dark and Light palettes. Dark uses #111D30 for the background, #1B2B43 for cards, #29405C for secondary surfaces, #F1F5FA for primary text, #AABBD0 for secondary text, #67B9D8 for the blue accent, #34465E for borders, #48C6A5 for success, and #FF737D for error. Light uses #EEF3F8, #FFFFFF, #DCE7F2, #1D3452, #5F7692, #2C6E99, #C7D5E4, #1E9A7A, and #D85A63 respectively, with #3F89B8 for active highlights.

Gold UI accents were replaced by theme-aware blue in Home navigation, Songbook numbers and categories, Discover headings and indicators, Queue numbering and controls, Remote controls, Connection headings, and notices. Light Songbook selection uses a solid blue fill with a white label; inactive Discover indicators retain a muted surface color. The connection tutorial card uses theme surfaces; its decorative device scene remains an illustration. Theme switching and its SQLite preference remain unchanged. The official logo asset was not edited; its SHA-256 at this milestone is `B58BA8D8BE533E6F8B8EF3DD8DA9A01C12C6DF136E61A3FB04915E7A0CB69FE1`.

Destructive and failure states remain red, while connected and success states remain green. Light error text uses a darker red (#B03944) for readable text on white; the approved #D85A63 remains the error accent. Contrast tests check primary text, secondary text, primary-button labels, and error text against their relevant surfaces at 4.5:1 or higher. No old gold color token remains in `mobile_app/lib`.

## Verification

- Focused Flutter tests: theme, motion/notices, floating search, Songbook, Remote/Queue, Connection, Home, and brand typography passed after updating one obsolete floating-search overlay color assertion. The final Songbook group passed 8/8, Remote/Queue 17/17, theme/search/notice group 31/31, and Discover group 15/15.
- Flutter analysis: no issues.
- Mobile debug APK: built through `tools/build-mobile-with-youtube.ps1` using the existing local key-safe configuration.
- No APK installation or live visual review was performed for this palette update. Physical and emulator visual acceptance remains pending.

## Changed files

- `mobile_app/lib/koke_theme.dart`
- `mobile_app/lib/koke_motion.dart`
- `mobile_app/lib/main.dart`
- `mobile_app/lib/remote_screens.dart`
- `mobile_app/lib/connection_modal.dart`
- `mobile_app/lib/connection_tutorial.dart`
- `mobile_app/lib/songbook/songbook_section.dart`
- `mobile_app/test/koke_theme_test.dart`
- `mobile_app/test/floating_search_test.dart`
- `mobile_app/test/connection_modal_test.dart`
- `mobile_app/test/widget_test.dart`
- `mobile_app/test/songbook/songbook_section_test.dart`
- `PROJECT_STATUS.md`
- `CHANGELOG.md`
- This report.

No TV, V2 protocol, search service, queue, or playback source changed.
