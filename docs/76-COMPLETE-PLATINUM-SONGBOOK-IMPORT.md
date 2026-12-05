# Phase 9.1 — Complete Platinum Volume 59 songbook import

**Source:** owner-supplied `1.-P-series-Volume-59-FULL-LIST.pdf` (SHA-256 `1CD18F37A92ECEF06FB03BA775019CA405CA2CC448BB1A43FC449D5`). No external song lists were used. The PDF, audio, lyrics and YouTube media are not included in the APK.

## Method

The existing `pdfjs-dist` positional extractor read all 78 pages from the attached PDF. The column-aware parser produced 7,646 numbered rows; the new complete-catalog builder processed every one of them. Titles and artists retain their printed spelling/capitalization. Printed numbers remain TEXT, preserving leading zeros. Each source row has its page, column, title, artist and original number, even when it consolidates into another song. The generator and verifier are documented in `tools/songbook/README.md`.

Consolidation uses Unicode decomposition, case folding, punctuation/spacing normalization and an exact normalized **title plus nonempty artist** match. Same-title/different-artist rows and explicit version/medley wording remain distinct. Rows without an artist are not consolidated. Nine repeated pairs were found: Ako’y Nagkamali/Cristy Mendoza; Barbie Girl/Aqua; Cotton Fields/CCR; I'll Be There For You/Bon Jovi; Naaalala Ka/Shamrock; S.O.S./Abba; Sa ‘Yo Lamang/Joey Albert; When I Grow Up/Pussycat Dolls; Zombie/Cranberries. Their 18 printed numbers remain as references. The two printed number collisions at `44384` and `44387` remain distinct songs.

| Measure | Count |
| --- | ---: |
| PDF pages read and represented | 78 / 78 |
| Raw numbered rows | 7,646 |
| Distinct title-and-artist entries | 7,637 |
| Duplicate rows consolidated | 9 |
| Missing titles | 0 |
| Missing artists | 84 |
| Prior visible source rows | 1,552 |
| Prior visible rows after this deduplication | 1,549 |
| Newly visible distinct entries | 6,088 |
| Net increase in visible entries | 6,085 |

| Browse category | Distinct entries |
| --- | ---: |
| OPM | 370 |
| International | 1,179 |
| Visayan | 124 |
| Ilocano | 37 |
| Needs review | 5,927 |
| **All** | **7,637** |

Visayan and Ilocano labels come from explicit source text. OPM/International retain the earlier conservative performer screen. The source has no reliable language/category label for most entries, so 5,927 are **Needs review** rather than guessed. The 84 missing-artist rows are visible with “Artist not listed”; no artist was invented. Printed text extraction can still contain source-layout or PDF text-layer anomalies, which should be corrected against individual pages when discovered. Identical title/artist text may represent different arrangements that the PDF does not distinguish; every original number remains available for later editorial separation.

## Database and interface

Phone SQLite schema 11 adds `songbook_song` (one canonical entry) and `songbook_reference` (all 7,646 printed rows). The import is transactional and idempotent by asset version. Schema-10 `songbook_entry`, historical approvals, phone data and TV data are left intact. The existing modal now defaults to All and offers OPM, International, Visayan, Ilocano and Needs review. A–Z filters, 50-row pages, local title/artist/**any source number** search and per-song karaoke YouTube search remain. Selecting a PDF row does not add a YouTube video directly to the TV queue; V2 playback and direct search were not changed. ADR-027 supersedes ADR-026's former public category filter.

## Verification

- PDF extraction: 78 pages, 7,646 numbered rows; no page omitted. A field-by-field comparison of the freshly extracted rows with the v2 references passed for all 7,646 IDs, numbers, titles, artists, pages and columns. The verifier also checks unique IDs, category totals, missing artists and number collisions.
- `node tools/songbook/verify-catalog.mjs mobile_app/assets/songbook/platinum-p59-v2.json`: **PASS**.
- `flutter analyze`: **PASS**, no issues.
- `flutter test`: **PASS**, 60 tests against final source, including v10-to-v11 preservation, full import, references, categories, modal and search tests. The Songbook widget test was rerun after its final Visayan-category assertion and passed.
- `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\build-mobile-with-youtube.ps1`: **PASS** against the final source. APK: `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` (207,510,254 bytes). APK inventory shows `platinum-p59-v2.json` and not the older v1 asset; the PDF is not bundled. The script kept the configured key out of build output.

No APK was installed, and no live phone Songbook browse or YouTube playback was claimed. The TV source was not modified. APK installation and on-device browse acceptance remain separate next steps.

## Changed files

`tools/songbook/build-complete-catalog.mjs`, `tools/songbook/verify-catalog.mjs`, `tools/songbook/README.md`, `mobile_app/assets/songbook/platinum-p59-v2.json`, `mobile_app/lib/catalog/migration_001.dart`, `mobile_app/lib/catalog/migration_011.dart`, `mobile_app/lib/catalog/catalog_database.dart`, `mobile_app/lib/songbook/songbook_repository.dart`, `mobile_app/lib/songbook/songbook_section.dart`, `mobile_app/pubspec.yaml`, `mobile_app/test/catalog/catalog_migration_002_test.dart`, `mobile_app/test/catalog/catalog_repository_test.dart`, `mobile_app/test/songbook/songbook_phase9_test.dart`, `mobile_app/test/songbook/songbook_section_test.dart`, `docs/04-DATABASE-DESIGN.md`, `docs/adr/ADR-026-offline-songbook-metadata.md`, `docs/adr/ADR-027-complete-platinum-songbook-index.md`, `docs/adr/README.md`, `README.md`, `PROJECT_STATUS.md`, `CHANGELOG.md`, and this report.
