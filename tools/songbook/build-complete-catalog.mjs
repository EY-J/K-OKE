// node build-complete-catalog.mjs <fresh-pdf-extraction.json> <complete-asset.json>
// The input is the full 78-page output of build-catalog.mjs, never its public subset.
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import fs from 'node:fs';

const [input, output] = process.argv.slice(2);
if (!input || !output) throw Error('Expected full extraction and output paths');
const source = JSON.parse(fs.readFileSync(input, 'utf8'));
assert.equal(source.source_pages, 78);
assert.equal(source.entries.length, 7646);
const normalize = value => value.normalize('NFKD').replace(/\p{M}/gu, '')
  .toLowerCase().replace(/&/g, ' and ').replace(/[.'’]/g, '')
  .replace(/[^a-z0-9]+/g, ' ').trim().replace(/\s+/g, ' ');
const classify = row => row.status === 'excluded_visayan' ? 'Visayan'
  : row.status === 'excluded_ilocano' ? 'Ilocano'
  : row.category ?? 'Needs review';
const priority = {'OPM': 0, 'International': 0, 'Visayan': 1, 'Ilocano': 1, 'Needs review': 2};
const byPair = new Map();
const entries = [];
const references = [];
for (const row of source.entries) {
  assert(row.title.trim());
  // An absent artist cannot establish song identity; keep such rows distinct.
  const pair = row.artist.trim() ? `${normalize(row.title)}\0${normalize(row.artist)}` : `missing-artist\0${row.id}`;
  let entry = byPair.get(pair);
  if (!entry) {
    entry = {
      id: crypto.createHash('sha256').update(`platinum-p59-song\0${row.id}`).digest('hex').slice(0, 24),
      original_number: row.original_number, title: row.title, artist: row.artist,
      category: classify(row), classification_reason: row.reason,
      source_page: row.source_page, source_column: row.source_column,
      source_numbers: [], source_row_ids: [],
    };
    byPair.set(pair, entry);
    entries.push(entry);
  } else if (priority[classify(row)] < priority[entry.category]) {
    entry.category = classify(row);
    entry.classification_reason = row.reason;
  }
  entry.source_numbers.push(row.original_number);
  entry.source_row_ids.push(row.id);
  references.push({
    id: row.id, song_id: entry.id, original_number: row.original_number,
    title: row.title, artist: row.artist,
    source_page: row.source_page, source_column: row.source_column,
  });
}
assert.equal(new Set(references.map(r => r.id)).size, 7646);
assert.equal(new Set(references.map(r => r.source_page)).size, 78);
const counts = Object.fromEntries(['OPM', 'International', 'Visayan', 'Ilocano', 'Needs review']
  .map(category => [category, entries.filter(e => e.category === category).length]));
const result = {
  catalog_version: 'platinum-p59-v2', source_volume: source.source_volume,
  source_pages: 78, raw_count: references.length, unique_count: entries.length,
  duplicates_consolidated: references.length - entries.length,
  counts, missing_artist_count: references.filter(r => !r.artist.trim()).length,
  entries, references,
};
fs.writeFileSync(output, JSON.stringify(result));
console.log(JSON.stringify({raw_count: result.raw_count, unique_count: result.unique_count,
  duplicates_consolidated: result.duplicates_consolidated, counts,
  missing_artist_count: result.missing_artist_count}));
