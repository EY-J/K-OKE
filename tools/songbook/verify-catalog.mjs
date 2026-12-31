import assert from 'node:assert/strict';
import fs from 'node:fs';
const [file, baselineFile] = process.argv.slice(2);
if (!file) throw Error('Expected complete catalog asset');
const source = JSON.parse(fs.readFileSync(file, 'utf8'));
const {entries, references} = source;
assert(['platinum-p59-v2', 'platinum-p-series-v3', 'koke-songbook-v4', 'koke-songbook-v5', 'koke-songbook-v6', 'koke-songbook-v7'].includes(source.catalog_version));
assert.equal(source.source_pages, 78);
assert.equal(references.length, source.raw_count);
const isKoke = row => /^[1-9]\d{5}$/.test(row.original_number);
const legacyReferences = references.filter(row => row.source_volume == null && !isKoke(row));
assert.equal(legacyReferences.length, 7646);
const legacyIds = new Set(legacyReferences.map(row => row.song_id));
const newEntries = entries.filter(row => row.source_volume != null || isKoke(row));
const newReferences = references.filter(row => row.source_volume != null || isKoke(row));
const volumes = source.addition_pages_by_volume ?? {};
const printedNumber = row => row.original_number.replace(/^0+(?=\d)/, '');
const claimedNumbers = new Set(legacyReferences.map(printedNumber));
const entriesById = new Map(entries.map(row => [row.id, row]));
assert.equal(newEntries.length, newReferences.length);
assert.equal(legacyIds.size, 7637);
for (const reference of newReferences) {
  const number = printedNumber(reference);
  assert(!claimedNumbers.has(number));
  claimedNumbers.add(number);
  if (isKoke(reference)) {
    assert(Number.isInteger(reference.source_record) && reference.source_record > 0);
    assert.equal(reference.source_volume, undefined);
    assert.equal(reference.source_page, 1);
    assert.equal(reference.source_column, 1);
    assert(Number(number) < source.next_koke_number);
  } else {
    assert(reference.source_page >= 1 && reference.source_page <= volumes[reference.source_volume]);
  }
  const entry = entriesById.get(reference.song_id);
  assert.equal(entry.source_volume, reference.source_volume);
  assert.equal(entry.original_number, reference.original_number);
  assert.equal(entry.title, reference.title);
  assert.equal(entry.artist, reference.artist);
  assert.equal(entry.source_batch, reference.source_batch);
  assert(['OPM', 'International'].includes(entry.category));
}
if (baselineFile) {
  const baseline = JSON.parse(fs.readFileSync(baselineFile, 'utf8'));
  if (source.catalog_version === 'koke-songbook-v6' && baseline.catalog_version === 'koke-songbook-v5') {
    assert.equal(entries.length, baseline.entries.length);
    assert.equal(references.length, baseline.references.length);
    assert.equal(source.next_koke_number, baseline.next_koke_number);
    for (const [index, entry] of entries.entries()) {
      const old = baseline.entries[index];
      if (entry.category === old.category) {
        assert.deepEqual(entry, old);
        continue;
      }
      const { category, classification_reason, classification_evidence, classification_performer, ...identity } = entry;
      const { category: oldCategory, classification_reason: oldReason, ...oldIdentity } = old;
      assert.equal(oldCategory, 'Needs review');
      assert(['OPM', 'International'].includes(category));
      assert(classification_reason && Object.keys(classification_evidence).length);
      assert.deepEqual(identity, oldIdentity);
    }
  } else {
    assert.deepEqual(entries.slice(0, baseline.entries.length), baseline.entries);
    if (source.catalog_version === 'koke-songbook-v7' && baseline.catalog_version === 'koke-songbook-v6') {
      const imported = entries.slice(baseline.entries.length);
      assert.equal(source.next_koke_number, baseline.next_koke_number + imported.length);
      const seen = new Set();
      for (const [index, entry] of imported.entries()) {
        assert.equal(entry.original_number, String(baseline.next_koke_number + index));
        assert.equal(entry.source_batch, 'koke-02a-karaoke-extended');
        assert(Object.keys(entry.classification_evidence).length);
        const reference = references[baseline.references.length + index];
        assert.equal(reference.song_id, entry.id);
        assert(!seen.has(reference.source_record));
        seen.add(reference.source_record);
      }
    }
  }
  assert.deepEqual(references.slice(0, baseline.references.length), baseline.references);
}
assert.equal(entries.length, source.unique_count);
assert.equal(entries.length + source.duplicates_consolidated, references.length);
assert.equal(new Set(entries.map(e => e.id)).size, entries.length);
assert.equal(new Set(references.map(r => r.id)).size, references.length);
assert.equal(new Set(legacyReferences.map(r => r.source_page)).size, 78);
const ids = new Set(entries.map(e => e.id));
assert(references.every(r => ids.has(r.song_id) && (isKoke(r) || /^\d{4,5}$/.test(r.original_number))));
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
