# Global mobile performance optimization — 2026-11-25

Status: **targeted changes implemented; final Flutter validation and APK build blocked by automatic approval review usage limit.** This report distinguishes measured host/widget results from Android profile-mode performance.

## Audit and baseline

The mobile UI uses asynchronous V2 networking and bounded reconnection retries. Search is submitted explicitly, deduplicates an in-flight identical query, and discards stale responses through a generation counter; typing does not issue remote YouTube requests. Controllers and focus nodes in Home and Songbook, the connection retry/heartbeat timers, socket, and HTTP client have disposal paths. The existing connection and YouTube security logic was left untouched.

Three concrete costs were identified before changing their implementations:

| Path | Baseline measurement | Cause |
| --- | --- | --- |
| Reopening an imported Songbook | 225 ms and one full asset load in a Windows `sqflite_common_ffi` widget test | `SongbookRepository.open` reloaded and parsed the 7,646-reference JSON before checking the existing import marker |
| Songbook first page at 390 × 844 | 50 of 50 rows built in a widget test | The modal used an outer `ListView` containing a `Column` of every row |
| Queue snapshot with 100 entries at 390 × 844 | 100 of 100 rows built in a widget test | A shrink-wrapped `AnimatedList` sat inside another scrolling list |

One running **debug** emulator snapshot of `com.koke.mobile` on `emulator-5556` reported 316,574 KB total PSS. It is a memory observation, not a before/after comparison. Android `gfxinfo` exposed only one startup frame for this Flutter surface, so it cannot support an FPS or jank conclusion. No profile-mode frame timeline was captured.

## Changes and measured outcomes

| Path | Change | Measurement after change |
| --- | --- | --- |
| Warm Songbook open | Check the stored volume/version marker and exact song/reference row counts before loading the JSON; retain full validation and import for new, mismatched, or incomplete databases | 4 ms, zero asset loads in the same host-side test |
| Songbook modal | Use one `CustomScrollView` with a lazy sliver of shared song rows; keep existing filters, search, pagination, numbering, and action callbacks | 10 of 50 rows initially built in the same phone-sized widget test |
| Queue screen | Use `SliverAnimatedList` as the queue's main lazy scroll sliver, still keyed by unique queue-entry ID and driven only by TV snapshots | 7 of 100 rows initially built in the same phone-sized widget test |
| Home session changes | Listen to V2 session updates around only the search result's Add control instead of rebuilding the whole Home and Discover tree | Structural reduction; frame-time benefit **not measured** |

These widget and host measurements establish less initial work. They do **not** establish a 60 FPS result, physical-device memory reduction, or production startup time. The first-ever catalog import still parses and validates the complete source data asynchronously; its cold host test took 953 ms in one run. No schema, song data, network protocol, or TV source changed.

## Validation actually executed

- Baseline warm-open test: **pass**, 225 ms and one asset load.
- Optimized warm-open test: **pass**, 4 ms and zero asset loads.
- Baseline/optimized Songbook row-count tests: **pass**, 50/50 then 10/50. The complete Songbook modal test file passed after its lazy-scroll test was updated.
- Baseline/optimized 100-entry Queue row-count tests: **pass**, 100/100 then 7/100.
- Final focused remote, search-session, migration, and full mobile regression tests: **not run**.
- Flutter analysis on the final source: **not run**.
- Android profile-mode timing and frame/memory comparison: **not run**.
- Key-safe mobile debug build from the final source: **not run**. The previously built APK predates this performance change.

The `flutter analyze` tool request was rejected **before execution** by automatic approval review because its usage limit was reached; the notice advised trying again after its reset. No alternate path was used to bypass that review. When access returns, run the focused Songbook, discovery, remote, motion, and floating-search tests, `flutter analyze`, then the existing key-safe `tools/build-mobile-with-youtube.ps1`. A profile-mode run on a representative phone is still needed before making an FPS claim.

## Exact changed files

- `mobile_app/lib/songbook/songbook_repository.dart`
- `mobile_app/lib/songbook/songbook_section.dart`
- `mobile_app/lib/songbook/songbook_modal.dart`
- `mobile_app/lib/koke_animated_items.dart`
- `mobile_app/lib/remote_screens.dart`
- `mobile_app/lib/main.dart`
- `mobile_app/test/songbook/songbook_open_performance_test.dart` (new)
- `mobile_app/test/songbook/songbook_modal_test.dart`
- `mobile_app/test/remote_ui_test.dart`
- `mobile_app/test/koke_motion_test.dart`
- `mobile_app/test/floating_search_test.dart`
- `PROJECT_STATUS.md`, `CHANGELOG.md`, and this report
