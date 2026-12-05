# Platinum Volume 59 complete extraction

The owner-supplied PDF and `pdfjs-dist` remain outside the APK. Use the supplied PDF as the only source; do not substitute external song lists.

```powershell
$base = Join-Path $env:TEMP 'koke-pdf-tools'
node tools/songbook/extract-pdf.mjs "$env:USERPROFILE\Downloads\1.-P-series-Volume-59-FULL-LIST.pdf" (Join-Path $base 'p59-pages.json') (Join-Path $base 'node_modules\pdfjs-dist\legacy\build\pdf.mjs')
node tools/songbook/build-catalog.mjs (Join-Path $base 'p59-pages.json') (Join-Path $base 'p59-raw.json')
node tools/songbook/build-complete-catalog.mjs (Join-Path $base 'p59-raw.json') mobile_app/assets/songbook/platinum-p59-v2.json
node tools/songbook/verify-catalog.mjs mobile_app/assets/songbook/platinum-p59-v2.json
```

The intermediate v1-shaped file contains **every** positional PDF row, including rows its old public browser excluded. The v2 builder reads all of them and retains every printed row as a source reference. The PDF is not packaged in the mobile application.
