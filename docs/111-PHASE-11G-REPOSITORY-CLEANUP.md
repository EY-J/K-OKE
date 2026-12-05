# Phase 11G — GitHub repository cleanup

**Date:** 2026-12-05<br>
**Status:** Documentation captures removed; source and test coverage retained.

## Scope and result

The local `main` and fetched `origin/main` both began at `33d8ac6dedf48c2a52e64af7c3396e0d69f2cce3`. The only pre-existing uncommitted content was the unsupported, untracked `mobile_app/ios/` scaffold; it was preserved. No production source, test source, signing configuration, or release APK was changed.

Removed **237 documentation screenshot PNGs** from the working tree: 230 in `docs/screenshots/` and seven older `docs/phase4-*.png` files. Two of the 237 were tracked in Git; the other 235 had been ignored locally. Also removed the screenshot-only `docs/screenshots/README.md` and `PUBLICATION-INVENTORY.csv`, leaving no `docs/screenshots/` directory. The current tree has no documentation images or screenshot gallery. Git history was not rewritten, so the two formerly tracked images may still be retrieved from older commits.

The **23 remaining tracked image assets** are required product resources: the two official Phone branding PNGs, ten Phone adaptive/legacy launcher PNGs, ten TV adaptive/legacy launcher PNGs, and one TV Leanback banner. They remain in application asset/resource directories. Fonts and their license texts remain. `.gitignore` now targets documentation screenshot paths and local emulator data without a broad `*.png` rule.

The README gallery was replaced with written documentation navigation and direct Xiaomi Mi TV Stick installation guidance. Historical reports retain their written observations and limitations; dead image links, filename lists, the screenshot-only approval section, and stale image-exclusion placeholders were removed. The initial-publication report is explicitly marked historical where it describes the two images present at that time. Current installation, connection, queue, unpairing, troubleshooting, developer and release guides remain linked from README.

Before cleanup, the published Markdown links resolved. Deleting the captures without editing docs would have left six broken relative image/inventory links. After cleanup, the repository-wide relative-link check reports **zero broken links**, and the Markdown image-link scan reports **zero links to deleted screenshots**. Historical prose may still mention past visual observations; it does not require missing image files.

## Test-file audit

Reviewed all **28 Phone** and **17 TV** test files, their named coverage, and their source/fixture references. There are no shared test files and no separate test fixture or utility files in these test trees; test helpers are local to the retained files. SHA-256 found no exact duplicate test files. No production or test file references the removed documentation image paths. Older V1 and migration names below protect current retirement or upgrade behavior, so their names alone are not grounds for deletion.

**A = essential behavior/security/data or responsive UI protection. B = useful valid coverage.** Every listed test file is retained. **Removed test files: none**; no file was proven redundant, obsolete, or unrelated.

### Phone: `mobile_app/test/`

| File | Class | Reason retained |
| --- | :---: | --- |
| `youtube_video_test.dart` | A | Validates YouTube IDs and URL forms before use. |
| `youtube_search_api_test.dart` | A | Covers search responses, errors, Android identity and redaction. |
| `widget_test.dart` | A | Protects Home actions, branding and navigation wiring. |
| `brand_typography_test.dart` | B | Checks bundled font and brand presentation. |
| `koke_theme_test.dart` | B | Checks palette contrast and persisted theme choice. |
| `koke_skeleton_test.dart` | B | Checks loading placeholders and narrow layouts. |
| `koke_motion_test.dart` | B | Checks interaction motion and accessibility behavior. |
| `history_cache_writer_test.dart` | A | Prevents stale or failed history writes from overwriting new state. |
| `floating_search_test.dart` | A | Covers search overlay, dismissal and queue-action wiring. |
| `discovery_home_test.dart` | A | Covers Discover carousel, recommendations and Home integration. |
| `connection_modal_test.dart` | A | Covers pairing controls, reconnect, unpair and connection states. |
| `queue_wait_estimate_test.dart` | A | Protects FIFO wait calculations and unknown/stale timing handling. |
| `my_library_test.dart` | A | Protects favorites/history persistence and session isolation. |
| `shared_session_test.dart` | A | Protects single-TV pairing, manual unpair, reconnect, snapshots, revisions and V1 rejection. |
| `live_karaoke_search_test.dart` | A | Covers karaoke screening, availability and duplicate lookup handling. |
| `remote_ui_test.dart` | A | Protects Queue/Remote controls and responsive presentation. |
| `singer_profile_test.dart` | A | Checks singer nickname persistence used for requests. |
| `catalog/catalog_repository_test.dart` | A | Covers catalog identity, database constraints and review-data integrity. |
| `catalog/catalog_migration_002_test.dart` | A | Protects upgrades from older installed catalog schemas. |
| `catalog/candidate_discovery_test.dart` | A | Covers candidate metadata and Android identity handling. |
| `songbook/trending_songs_test.dart` | A | Covers chart filtering, cache expiry and selection rotation. |
| `songbook/song_discovery_test.dart` | A | Covers category relevance and selection freshness. |
| `songbook/songbook_section_test.dart` | A | Protects Songbook filters, rows and search actions. |
| `songbook/songbook_phase9_test.dart` | A | Protects the complete PDF-derived import and source references. |
| `songbook/songbook_open_performance_test.dart` | B | Guards warm-open reuse of the imported catalog. |
| `songbook/songbook_modal_test.dart` | A | Protects modal behavior, scrolling and narrow screens. |
| `songbook/recommendation_rotation_test.dart` | A | Covers local rotation, source alternation and repeat avoidance. |
| `songbook/dynamic_discovery_test.dart` | A | Covers online cache, budget and offline fallback. |

### TV: `tv_app/app/src/test/java/com/koke/tv/`

| File | Class | Reason retained |
| --- | :---: | --- |
| `V2SessionHubSocketTest.kt` | A | Covers authenticated multi-phone WSS commands, synchronization and backpressure. |
| `V2JoinAuthorityTest.kt` | A | Covers invitation, guest PIN and session opening rules. |
| `TvYouTubePlaybackDriverTest.kt` | A | Covers the existing official IFrame playback driver. |
| `TvYouTubeAvailabilityTest.kt` | A | Protects independent TV video eligibility verification. |
| `TvV2YouTubeEventMapperTest.kt` | A | Rejects stale events and limits permanent-error skips. |
| `TvV2DebugWriteGateTest.kt` | A | Ensures release cannot enable development-only write gates. |
| `TvStageUiPresentationTest.kt` | B | Covers Stage Mode presentation without changing player state. |
| `TvSharedQueueTest.kt` | A | Protects FIFO queue revisions, duplicates and persistence. |
| `TvSharedPlaybackTest.kt` | A | Protects automatic advance, restart recovery and playback revisions. |
| `TvSessionAuthorityTest.kt` | A | Protects the one-way V2 authority latch and V1 mutation isolation. |
| `TvServerRetryPolicyTest.kt` | A | Bounds listener retries during network failures. |
| `TvQueueWaitingPresentationTest.kt` | B | Checks TV wait-label presentation from authoritative timing. |
| `TvQueueTimingTest.kt` | A | Protects queue timing calculations and stale timing handling. |
| `TvPlaybackHistoryTest.kt` | A | Protects confirmed-play history and duplicate-event rejection. |
| `TvOwnerPinTest.kt` | A | Protects privileged TV-local Owner PIN authorization. |
| `TvKaraokeRegistryTest.kt` | A | Protects registry persistence, eligibility and revocation. |
| `TvJoinUiPresentationTest.kt` | A | Protects real join-screen invitation and connected-phone UI state. |

## Validation and release impact

The image removal is confined to documentation paths; a source/test reference search found no dependency on those files. All 45 test files were retained, so no test cleanup changed executable coverage. Flutter analysis and TV/Phone test suites were not rerun because no Phone/TV source, configuration or test infrastructure changed. No APK was rebuilt or installed. The existing [device-acceptance pre-release](https://github.com/EY-J/K-OKE/releases/tag/koke-2026.12.05-rc1) and its two signed APK assets remain unchanged.

The final cleanup commit and normal push result are recorded in the task's final report after remote verification. The release tag continues to identify the pre-cleanup device-acceptance source snapshot; no Git history or release asset was rewritten.
