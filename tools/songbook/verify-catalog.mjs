import assert from 'node:assert/strict';
import fs from 'node:fs';
const file = process.argv[2];
if (!file) throw Error('Expected complete catalog asset');
const source = JSON.parse(fs.readFileSync(file, 'utf8'));
const {entries, references} = source;
assert.equal(source.catalog_version, 'platinum-p59-v2');
assert.equal(source.source_pages, 78);
assert.equal(source.raw_count, 7646);
assert.equal(references.length, 7646);
assert.equal(entries.length, source.unique_count);
assert.equal(entries.length + source.duplicates_consolidated, 7646);
assert.equal(new Set(entries.map(e => e.id)).size, entries.length);
assert.equal(new Set(references.map(r => r.id)).size, 7646);
assert.equal(new Set(references.map(r => r.source_page)).size, 78);
const ids = new Set(entries.map(e => e.id));
assert(references.every(r => ids.has(r.song_id) && /^\d{4,5}$/.test(r.original_number)));
assert.equal(references.filter(r => !r.artist.trim()).length, source.missing_artist_count);
for (const [category, count] of Object.entries(source.counts)) {
  assert.equal(entries.filter(e => e.category === category).length, count);
}
assert.equal(Object.values(source.counts).reduce((a, b) => a + b, 0), entries.length);
assert(references.some(r => r.title === 'Ang Huling El Bimbo' && r.original_number === '3057'));
assert(references.some(r => r.title === 'Zombie' && r.original_number === '0079'));
assert.equal(references.filter(r => r.original_number === '44384').length, 2);
assert.equal(new Set(references.filter(r => r.original_number === '44384').map(r => r.song_id)).size, 2);
console.log(JSON.stringify({pages:78, raw:references.length, unique:entries.length,
  consolidated:source.duplicates_consolidated, categories:source.counts,
  missingArtists:source.missing_artist_count}));
