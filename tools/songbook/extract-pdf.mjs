// node extract-pdf.mjs <source.pdf> <text-items.json> <path-to-pdfjs-dist/pdf.mjs>
// The PDF and pdfjs-dist stay outside the application package.
import fs from 'node:fs';
import {pathToFileURL} from 'node:url';
const [input, output, modulePath] = process.argv.slice(2);
if (!input || !output || !modulePath) throw Error('Expected PDF, JSON output and pdfjs-dist module path');
const {getDocument} = await import(pathToFileURL(modulePath));
const pdf = await getDocument({data: new Uint8Array(fs.readFileSync(input)), useSystemFonts: true, disableFontFace: true}).promise;
if (pdf.numPages !== 78) throw Error(`Expected 78 pages, got ${pdf.numPages}`);
const pages = [];
for (let n = 1; n <= pdf.numPages; n++) {
  const page = await pdf.getPage(n);
  const content = await page.getTextContent();
  pages.push({page: n, items: content.items.filter(item => item.str?.trim()).map(item => ({
    x: Math.round(item.transform[4] * 10) / 10,
    y: Math.round(item.transform[5] * 10) / 10,
    text: item.str.trim(),
  }))});
}
fs.writeFileSync(output, JSON.stringify(pages));
console.log(`Extracted positioned text from ${pages.length} pages`);
