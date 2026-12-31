# Platinum Volume 59 complete extraction

The source checkout includes the active v7 artifact and the v5 and v6 metadata snapshots used by the upgrade tests. Historical v3 and v4 snapshots, raw provider inputs, excluded-candidate CSVs and row-level import audits are kept locally. The historical regeneration commands require those owner-supplied files or the corresponding offline generation steps. Building and testing the current app uses the included snapshots and does not require raw datasets.

The owner-supplied PDF and `pdfjs-dist` remain outside the APK. Use the supplied PDF as the only source; do not substitute external song lists.

```powershell
$base = Join-Path $env:TEMP 'koke-pdf-tools'
node tools/songbook/extract-pdf.mjs "$env:USERPROFILE\Downloads\1.-P-series-Volume-59-FULL-LIST.pdf" (Join-Path $base 'p59-pages.json') (Join-Path $base 'node_modules\pdfjs-dist\legacy\build\pdf.mjs')
node tools/songbook/build-catalog.mjs (Join-Path $base 'p59-pages.json') (Join-Path $base 'p59-raw.json')
node tools/songbook/build-complete-catalog.mjs (Join-Path $base 'p59-raw.json') mobile_app/assets/songbook/platinum-p59-v2.json
node tools/songbook/verify-catalog.mjs mobile_app/assets/songbook/platinum-p59-v2.json
```

The intermediate v1-shaped file contains **every** positional PDF row, including rows its old public browser excluded. The v2 builder reads all of them and retains every printed row as a source reference. The PDF is not packaged in the mobile application.

## Expanded catalog

The v3 asset is the Platinum-only baseline. The Volume 59 asset remains available as the earlier merge and verification baseline. Generate the expanded catalog from that asset and the supplied JSON index for Volumes 61, 64, 67, 69 and 73.

```powershell
node tools/songbook/merge-additions.mjs mobile_app/assets/songbook/platinum-p59-v2.json "$env:USERPROFILE\Downloads\K-OKE-Songbook-Additions.json" mobile_app/assets/songbook/platinum-p-series-v3.json tools/songbook/additions-review.json
node tools/songbook/verify-catalog.mjs mobile_app/assets/songbook/platinum-p-series-v3.json mobile_app/assets/songbook/platinum-p59-v2.json
```

The expanded catalog retains every Volume 59 ID and printed reference. Added rows retain the submitted volume and page. Their column value 1 represents the supplied flat index. The source PDF column was unavailable. The [review file](additions-review.json) records exclusions and counts. The app adds the new rows in a transaction on the next Songbook or Discover open.

## Historical v4 Phone catalog

The previous Phone catalog used mobile_app/assets/songbook/koke-songbook-v4.json. It includes the v3 Platinum catalog and 8,309 reviewed rows from K-OKE-01-Karaoke-Priority.csv. The local audit file, priority-audit.json, records duplicates, invalid records and candidates needing review. The asset records the CSV data row index, with the header excluded. Page and column 1 describe the flat source, whose original song numbers were unavailable.

The v4 expansion allocated 100000 through 108308. The v4 asset remains the baseline for the audited v5 recovery.

```powershell
node tools/songbook/merge-priority.mjs mobile_app/assets/songbook/platinum-p-series-v3.json "$env:USERPROFILE\Downloads\K-OKE-01-Karaoke-Priority.csv" koke-songbook-v4 mobile_app/assets/songbook/koke-songbook-v4.json tools/songbook/priority-audit.json
node tools/songbook/verify-catalog.mjs mobile_app/assets/songbook/koke-songbook-v4.json mobile_app/assets/songbook/platinum-p-series-v3.json
```

## Historical v5 Phone catalog

The previous Phone catalog used mobile_app/assets/songbook/koke-songbook-v5.json. V5 retains every v4 song and reference and appends verified candidates from the earlier import audit. Recovered Platinum rows keep their printed numbers. New K-OKE numbers continue from 108309. The next unused number is 111250.

The classifier uses established catalog credits and a local [artist registry](verified-artists.json) with sources. Wikidata origin claims or explicit artist descriptions are linked to MusicBrainz artist records. Label and music-industry sources verify additional performers and individual [track-credit corrections](v5-track-credits.json). Aliases apply at the artist level only when the identity is established. Track-specific corrections stay scoped. Joint credits require a shared classification unless the full group has its own verified identity. A featured credit follows the lead performer. Conflicting and unverified records remain in the review CSV.

```powershell
node tools/songbook/recover-v5.mjs mobile_app/assets/songbook/koke-songbook-v4.json artifacts/songbook-audit/v4-recoverable-exclusions.csv mobile_app/assets/songbook/koke-songbook-v5.json artifacts/songbook-audit/v5-unresolved.csv
node tools/songbook/verify-catalog.mjs mobile_app/assets/songbook/koke-songbook-v5.json mobile_app/assets/songbook/koke-songbook-v4.json
node --test tools/songbook/artist-classification.test.mjs
```

For future imports in the Priority CSV format, use merge-priority.mjs with the current catalog as the base and a new catalog version and output path. The historical v4 command retains its original rules so the audit can still be reproduced. All classification and import decisions run from local files.

## Historical v6 Phone catalog

V6 changes legacy classifications in place. It preserves 19,730 song IDs, all 19,739 number references and the next K-OKE number of 111250. The OPM tab shows 3,003 OPM, 124 Visayan and 37 Ilocano entries. The internal regional labels remain unchanged. International shows 14,477 entries and All shows the full catalog, including 2,089 that still need review.

The importer starts with prior catalog evidence and the original artist registry. The [legacy artist supplement](verified-legacy-artists.json) contains public sources and verified aliases that future imports can reuse. The [recording decisions](v6-track-classifications.json) handle ambiguous credits by title. V6 records the evidence on each changed row. Generic credits, missing performers, and unresolved identities stay in the local CSV. The v5 recovery command uses its original registry snapshot.

```powershell
node tools/songbook/classify-v6.mjs mobile_app/assets/songbook/koke-songbook-v5.json mobile_app/assets/songbook/koke-songbook-v6.json artifacts/songbook-audit/v6-unresolved-classifications.csv
node tools/songbook/verify-catalog.mjs mobile_app/assets/songbook/koke-songbook-v6.json mobile_app/assets/songbook/koke-songbook-v5.json
```

## Current v7 Phone catalog

V7 imports the owner-supplied Extended 02A CSV with the same offline generator and permanent numbering. Every v6 entry and reference remains intact. New K-OKE numbers run from 111250 through 144120. The next unused number is 144121.

The [Extended registry](verified-extended-artists.json) records performer evidence and aliases. [Track-specific decisions](extended-track-classifications.json) resolve sourced homonyms without changing their existing catalog counterparts. The excluded-candidate CSV records original source rows and separates duplicates, invalid records, unclassified performers and ambiguous matches.

```powershell
$audit = Join-Path $env:TEMP "koke-v7-import-audit.json"
node tools/songbook/merge-priority.mjs mobile_app/assets/songbook/koke-songbook-v6.json "$env:USERPROFILE/Downloads/K-OKE-02A-Karaoke-Extended.csv" koke-songbook-v7 mobile_app/assets/songbook/koke-songbook-v7.json $audit artifacts/songbook-audit/v7-excluded-candidates.csv koke-02a-karaoke-extended
node tools/songbook/verify-catalog.mjs mobile_app/assets/songbook/koke-songbook-v7.json mobile_app/assets/songbook/koke-songbook-v6.json
```
