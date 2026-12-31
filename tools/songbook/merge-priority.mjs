// node merge-priority.mjs <current.json> <provider.csv> <next-version> <output.json> <audit.json> [review.csv] [source-batch]
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { createArtistClassifier } from './artist-classification.mjs';
import { artistKey, buildDuplicateIndex, csvRecords, identity, invalidProviderRecord } from './import-rules.mjs';

const [basePath, csvPath, version, output, auditPath, reviewPath, sourceBatch] = process.argv.slice(2);
assert(basePath && csvPath && version && output && auditPath);
const paths = [basePath, csvPath, output, auditPath, ...(reviewPath ? [reviewPath] : [])];
assert.equal(new Set(paths.map(file => path.resolve(file).toLowerCase())).size, paths.length);
if (sourceBatch) assert.match(sourceBatch, /^[a-z0-9-]+$/);
const base = JSON.parse(fs.readFileSync(basePath, 'utf8'));
assert.equal(base.unique_count, base.entries.length);
assert.equal(base.raw_count, base.references.length);
const editorial = JSON.parse(fs.readFileSync(new URL('./priority-performers.json', import.meta.url), 'utf8'));

const csv = csvRecords(new TextDecoder('utf-8', { fatal: true }).decode(fs.readFileSync(csvPath)));
assert.deepEqual(csv.next().value, ['title', 'artist', 'karaoke_sources', 'chart_markets', 'language_if_listed']);

const verified = version === 'koke-songbook-v4' ? null : createArtistClassifier(base);
const donorIds = new Map();
if (sourceBatch) {
  assert(verified, 'The historical v4 import does not support source batches');
  assert(!base.references.some(row => row.source_batch === sourceBatch), 'Use a fresh source-batch ID for each import');
  for (const row of base.entries) {
    if (row.category !== 'OPM' && row.category !== 'International') continue;
    const { artist } = verified.songIdentity(row.title, row.classification_performer ?? row.artist);
    if (!donorIds.has(artist)) donorIds.set(artist, row.id);
  }
}
const songIdentity = verified?.songIdentity ?? identity;
const trackCreditKey = (title, artist) => title.toLowerCase() + '\0' + artist.toLowerCase();
const trackCredits = new Map();
if (sourceBatch === 'koke-02a-karaoke-extended') {
  const scoped = JSON.parse(fs.readFileSync(new URL('./extended-track-classifications.json', import.meta.url), 'utf8'));
  for (const row of scoped) {
    const key = trackCreditKey(row.title, row.artist);
    assert(!trackCredits.has(key) && /^https:\/\//.test(row.source));
    trackCredits.set(key, row);
  }
}
const categoryEvidence = new Map();
function classifyArtist(artist, category) {
  if (!categoryEvidence.has(artist)) categoryEvidence.set(artist, new Set());
  categoryEvidence.get(artist).add(category);
}
for (const { title, artist, category } of base.entries) {
  if (['OPM', 'International'].includes(category)) {
    classifyArtist(identity(title, artist).artist, category);
  }
}
for (const [category, artists] of Object.entries(editorial)) {
  for (const artist of artists.split('|')) classifyArtist(artistKey(artist), category);
}

const { exact, remember, possibleMatch } = buildDuplicateIndex(base, songIdentity);

const entries = [...base.entries];
const references = [...base.references];
const numbers = new Set(references.map(row => Number(row.original_number)));
let nextNumber = base.next_koke_number ?? 100000;
for (const number of numbers) nextNumber = Math.max(nextNumber, number + 1);
const report = {duplicates: [], invalid: [], manual_review: []};
const performerEvidence = classification => {
  const performers = classification.performers;
  const registry = performers.map(artist => verified.records.get(artist)?.name).filter(Boolean);
  const existing = performers.map(artist => donorIds.get(artist)).filter(Boolean);
  assert(registry.length || existing.length, 'Accepted performer lacks classification evidence');
  return {
    ...(registry.length ? { registry_performers: registry } : {}),
    ...(existing.length ? { catalog_song_ids: existing } : {}),
  };
};
const idFor = (type, number) => createHash('sha256').update(['koke', type, number].join('\0')).digest('hex').slice(0, 24);
const idIndex = new Set([...entries, ...references].map(row => row.id));
let record = 0;
for (const fields of csv) {
  record++;
  const [title, artist, providers, markets, language] = fields.map(value => value.trim());
  const metadata = {record, title, artist, providers, markets, language};
  if (invalidProviderRecord(fields)) {
    report.invalid.push({...metadata, reason: 'Incomplete or non-performer source record'});
    continue;
  }
  const scoped = trackCredits.get(trackCreditKey(title, artist));
  const performer = scoped?.performer ?? artist;
  const song = songIdentity(title, performer);
  if (!song.title || !song.artist) {
    report.invalid.push({...metadata, reason: 'Title or performer is missing after normalization'});
    continue;
  }
  const duplicate = exact.get(song.full);
  if (duplicate) {
    report.duplicates.push({...metadata, existing_number: duplicate.number});
    continue;
  }
  const similar = possibleMatch(song);
  const classifications = categoryEvidence.get(song.artist);
  const classification = verified?.classify(title, performer);
  const [category] = classification ? [classification.category] : classifications?.size === 1 ? classifications : [];
  if (similar || !category) {
    report.manual_review.push({
      ...metadata,
      reason: similar ? 'Possible alternate credit, edition, spelling, or unknown legacy performer'
        : classification?.reason ?? (classifications ? 'Conflicting performer evidence' : 'Performer classification not established'),
      ...(similar ? {possible_existing_number: similar.number} : {}),
    });
    continue;
  }
  assert(nextNumber >= 100000 && nextNumber <= 999999, 'K-OKE song-number range exhausted');
  const number = String(nextNumber++);
  assert(!numbers.has(Number(number)));
  numbers.add(Number(number));
  const songId = idFor('song', number);
  const refId = idFor('reference', number);
  assert(!idIndex.has(songId) && !idIndex.has(refId));
  idIndex.add(songId);
  idIndex.add(refId);
  // The flat CSV has no physical page or column. The source record index
  // provides the provenance; 1/1 satisfies the existing offline schema.
  const display = {original_number: number, title: song.displayTitle, artist, source_page: 1, source_column: 1};
  entries.push({
    id: songId, ...display, category, classification_reason: classification?.reason ?? 'Reviewed lead performer classification',
    ...(sourceBatch ? {
      source_batch: sourceBatch,
      classification_evidence: {
        ...performerEvidence(classification),
        ...(scoped ? { recording_source: scoped.source } : {}),
      },
    } : {}),
    ...(scoped ? { classification_performer: performer } : {}),
    source_numbers: [number], source_row_ids: [refId],
  });
  references.push({
    id: refId, song_id: songId, ...display, source_record: record,
    ...(sourceBatch ? { source_batch: sourceBatch } : {}),
    ...(title !== song.displayTitle ? {source_title: title} : {}),
  });
  remember(song.displayTitle, performer, number);
}

const counts = Object.fromEntries(Object.keys(base.counts)
  .map(category => [category, entries.filter(row => row.category === category).length]));
const added = entries.length - base.entries.length;
const summary = {
  original: base.entries.length, processed: record, added,
  duplicates: report.duplicates.length, invalid: report.invalid.length,
  manual_review: report.manual_review.length,
  range: added ? [nextNumber - added, nextNumber - 1] : [],
  next_koke_number: nextNumber, total: entries.length, references: references.length, counts,
};
assert.equal(added + summary.duplicates + summary.invalid + summary.manual_review, record);
fs.writeFileSync(output, JSON.stringify({
  ...base, catalog_version: version, next_koke_number: nextNumber,
  raw_count: references.length, unique_count: entries.length, counts, entries, references,
}));
fs.writeFileSync(auditPath, JSON.stringify({summary, ...report}, null, 2) + '\n');
if (reviewPath) {
  const rowFor = (row, disposition) => ({
    ...row,
    disposition,
    reason: row.reason ?? 'Normalized track and performer already in the catalog',
  });
  const review = [
    ...report.duplicates.map(row => rowFor(row, 'duplicate')),
    ...report.invalid.map(row => rowFor(row, 'invalid')),
    ...report.manual_review.map(row => rowFor(row, row.possible_existing_number ||
      /conflicting|different classifications/i.test(row.reason) ? 'ambiguous' : 'unclassified')),
  ].sort((a, b) => a.record - b.record);
  const columns = [
    'record', 'title', 'artist', 'providers', 'markets', 'language',
    'disposition', 'reason', 'existing_number', 'possible_existing_number',
  ];
  const field = value => '"' + String(value ?? '').replace(/"/g, '""') + '"';
  fs.writeFileSync(reviewPath, '\uFEFF' + [columns.join(','),
    ...review.map(row => columns.map(column => field(row[column])).join(',')),
  ].join('\r\n') + '\r\n');
  console.log(JSON.stringify({
    ...summary,
    excluded: Object.fromEntries([...Map.groupBy(review, row => row.disposition)]
      .map(([disposition, rows]) => [disposition, rows.length])),
    asset_bytes: fs.statSync(output).size,
  }));
} else {
  console.log(JSON.stringify(summary));
}
