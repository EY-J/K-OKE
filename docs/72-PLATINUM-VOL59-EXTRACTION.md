# Phase 9 — Platinum Volume 59 extraction audit

**Source:** Owner-supplied `%USERPROFILE%\Downloads\1.-P-series-Volume-59-FULL-LIST.pdf`, SHA-256 `1CD18F37A92ECEF06FB03BA775019CA405CA2CC448BB5272348BB1A43FC449D5`. The original is the 78-page Platinum Karaoke P-Series Volume 59 index. The PDF is not copied into the repository or APK. The generated asset contains number, title, artist, source page/column and classification metadata only; it contains no lyrics, audio or YouTube video IDs.

## Extraction method and audit

`tools/songbook/extract-pdf.mjs` obtains positioned text from all 78 pages using an externally installed `pdfjs-dist` module. `tools/songbook/build-catalog.mjs` reads text in the PDF's native item order, separately for the three printed columns, then joins wrapped title and artist lines around each four/five-digit number. It skips centered alphabet headings. Pages 1, 3, 39 and 78 were rendered and visually checked against their printed layout. In particular, page 3 has a wrapped artist and a blank artist cell; page 39 contains a graphic advertisement; page 78 includes a `Z` heading. Page 1 preserves number `0092`, and page 78 preserves `0079` for “Zombie.”

| Result | Count |
| --- | ---: |
| Pages inspected by extractor | 78 |
| Numbered source rows | 7,646 |
| OPM included | 370 |
| International included | 1,182 |
| Visayan/Cebuano/Bisrock excluded | 124 |
| Ilocano/Ilokano excluded | 37 |
| Needs manual review | 5,933 |
| Blank source artist | 84 |
| Suspicious text-layer rows | 199 |
| Exact `(number,title,artist)` duplicates | 0 |
| Printed number collisions | 2 numbers / 4 rows |

Printed number `44384` occurs for “Milkshake” and “My Milkshake” by Kelis; `44387` occurs for “I Surrender” and “Surrender” by Laura Pausini. All four rows remain private `needs_review`; none is silently merged or renumbered. Internal IDs derive from source page, column, number, title and artist, so the printed number is never used as a unique key. Empty artists and suspicious text-layer strings likewise remain private. Source spelling is preserved; no missing title or artist is fabricated.

## Reproduce

From the repository root in PowerShell, with the owner's source PDF available and Node.js installed:

```powershell
npm install --prefix "$env:TEMP\koke-pdf-tools" pdfjs-dist@6.5.438
$module = Join-Path $env:TEMP 'koke-pdf-tools\node_modules\pdfjs-dist\legacy\build\pdf.mjs'
$items = Join-Path $env:TEMP 'koke-vol59-items.json'
node tools/songbook/extract-pdf.mjs "$env:USERPROFILE\Downloads\1.-P-series-Volume-59-FULL-LIST.pdf" $items $module
node tools/songbook/build-catalog.mjs $items mobile_app/assets/songbook/platinum-p59-v1.json
node tools/songbook/verify-catalog.mjs mobile_app/assets/songbook/platinum-p59-v1.json
```

The external npm package is an extraction tool, not an app dependency. Compare the source SHA-256 before regenerating. A different PDF layout or page count intentionally fails the extractor; do not silently substitute another songbook. For a corrected metadata release, change the asset version and audit the changes before distribution.

The committed scripts were run again from the supplied PDF after implementation. Their generated asset matched the packaged JSON byte for byte (SHA-256 `FB8374A4091D149611CEAEF129E46E1A8E7A9E07D93962EC726AE9089B2FDA74`).
