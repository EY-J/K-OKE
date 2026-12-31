// node classify-v6.mjs <v5.json> <v6.json> <unresolved.csv>
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { createArtistClassifier, loadArtistRegistry } from './artist-classification.mjs';
import { artistKey, key } from './import-rules.mjs';

const [input, output, review] = process.argv.slice(2);
assert(input && output && review);
assert.equal(new Set([input, output, review].map(file => path.resolve(file).toLowerCase())).size, 3);
const read = file => JSON.parse(fs.readFileSync(file, 'utf8'));
const v5 = read(input);
assert.equal(v5.catalog_version, 'koke-songbook-v5');
assert.equal(v5.entries.length, 19730);
assert.equal(v5.references.length, 19739);
assert.equal(v5.counts['Needs review'], 5927);
const registry = loadArtistRegistry({ includeExtended: false });
const initial = new Set(loadArtistRegistry({ includeLegacy: false }).map(row => artistKey(row.name)));
const classifier = createArtistClassifier(v5, registry);
const scoped = read(new URL('./v6-track-classifications.json', import.meta.url));
const scopedArtists = new Set();
const scopedTracks = new Map();
for (const { credit, performer, titles, source } of scoped) {
  const artist = artistKey(credit);
  assert(artist && /^https:\/\//.test(source));
  scopedArtists.add(artist);
  for (const title of titles) {
    const pair = artist + '\0' + key(title);
    assert(!scopedTracks.has(pair), 'Repeated scoped track: ' + title);
    scopedTracks.set(pair, { performer, source });
  }
}

const genericCredit = /^(?:various(?:artists?)?|unknown|traditional|christmas(?:songs?|carols?)?|gospel(?:songs?)?|instrumental|medley|songs?|opm|themesongs?|folk(?:songs?)?|nurseryrhymes?|nationalanthem|praisesong|worshipsong|karaoke|notspecified|na|x)$/;
const uncertainArtists = new Set([
  'Nina', 'Bamboo', 'Bread', 'Chicago', 'Aqua', 'Kiss', 'Police', 'Colors', 'Impact',
  'Kenia', 'Shadow', 'Europe', 'Heart', 'America', 'Journey', 'Boston', 'Eagles',
  'Queen', 'Live', 'Train', 'Texas', 'Blue', 'Usher', 'Seal', 'Jewel', 'Pink',
  'Apo', 'Kaye', 'Kayla', 'Sullivan', 'Sullivans', 'The Meadows',
].map(artistKey));
const priorByArtist = new Map();
const priorTracks = new Map();
for (const song of v5.entries) {
  if (song.category !== 'OPM' && song.category !== 'International') continue;
  const id = classifier.songIdentity(song.title, song.classification_performer ?? song.artist);
  if (!id.artist) continue;
  if (!priorByArtist.has(id.artist)) priorByArtist.set(id.artist, song.id);
  if (!priorTracks.has(id.full)) priorTracks.set(id.full, []);
  priorTracks.get(id.full).push(song);
}
const fallbackTracks = new Map();
for (const song of v5.entries) {
  if (song.category !== 'OPM' && song.category !== 'International') continue;
  const pair = artistKey(song.artist) + '\0' + key(song.title);
  if (song.classification_performer && !fallbackTracks.has(pair)) fallbackTracks.set(pair, song);
}

const held = [];
const recovered = { OPM: 0, International: 0 };
const reviewedPerformers = new Set();
const newlyUsed = new Set();
const evidenceTotals = new Map();
function unresolved(row, reason) {
  held.push({ ...row, review_reason: reason });
  return row;
}
const entries = v5.entries.map(row => {
  if (row.category !== 'Needs review') return row;
  assert(row.source_volume == null && /^\d{4,5}$/.test(row.original_number));
  const id = classifier.songIdentity(row.title, row.artist);
  if (!id.artist) return unresolved(row, 'Missing performer credit');
  reviewedPerformers.add(id.artist);
  const rawLead = artistKey(id.lead);
  if (genericCredit.test(rawLead)) return unresolved(row, 'Generic source credit, performer unidentified');
  if (row.classification_reason === 'Source number collision') {
    return unresolved(row, 'Legacy printed number refers to multiple rows');
  }
  const pair = rawLead + '\0' + key(row.title);
  const decisionForTrack = scopedTracks.get(pair);
  const catalogTrack = fallbackTracks.get(pair);
  const exact = priorTracks.get(id.full) ?? [];
  const exactCategories = new Set(exact.map(song => song.category));
  if (exactCategories.size > 1) return unresolved(row, 'Matching catalog tracks have conflicting classifications');
  if (!decisionForTrack && !catalogTrack && !exact.length &&
      (uncertainArtists.has(rawLead) || scopedArtists.has(rawLead))) {
    return unresolved(row, 'Artist name is ambiguous without a verified recording credit');
  }
  const decision = classifier.classify(
    row.title, decisionForTrack?.performer ?? catalogTrack?.classification_performer ?? row.artist,
  );
  if (!decision.category) return unresolved(row, decision.reason);
  const matched = catalogTrack ?? exact.find(song => song.category === decision.category);
  // A verified artist can resolve a legacy title-format anomaly without
  // rewriting the source title or reconstructing a damaged artist credit.
  if (row.classification_reason === 'Source text anomaly' && !matched && !decisionForTrack &&
      /\d/.test(row.artist) && !classifier.records.has(id.artist) && !classifier.existing.has(id.artist)) {
    return unresolved(row, 'Unverified legacy performer spelling');
  }
  const evidence = matched ? { catalog_song_ids: [matched.id] } : {};
  if (decisionForTrack) evidence.recording_source = decisionForTrack.source;
  const registryArtists = decision.performers.filter(artist => classifier.records.has(artist));
  const catalogIds = decision.performers.filter(artist => classifier.existing.has(artist)).map(artist => priorByArtist.get(artist));
  if (registryArtists.length) evidence.registry_performers = registryArtists.map(artist => classifier.records.get(artist).name);
  if (!matched && catalogIds.length) evidence.catalog_song_ids = [...new Set(catalogIds)];
  assert(Object.keys(evidence).length, 'Classification is missing evidence');
  for (const artist of registryArtists) {
    if (!initial.has(artist)) newlyUsed.add(artist);
  }
  const reason = decisionForTrack || matched ? 'Verified recording credit' : decision.reason;
  evidenceTotals.set(reason, (evidenceTotals.get(reason) ?? 0) + 1);
  recovered[decision.category]++;
  const classificationPerformer = decisionForTrack?.performer ?? catalogTrack?.classification_performer;
  return {
    ...row,
    category: decision.category,
    classification_reason: reason,
    ...(classificationPerformer ? { classification_performer: classificationPerformer } : {}),
    classification_evidence: evidence,
  };
});
const counts = Object.fromEntries([...Map.groupBy(entries, song => song.category)].map(([category, songs]) => [category, songs.length]));
assert.equal(held.length + recovered.OPM + recovered.International, v5.counts['Needs review']);
assert.equal(held.length, counts['Needs review']);
const opmVisible = data => data.OPM + data.Visayan + data.Ilocano;
const coverage = unresolved => (100 * (1 - unresolved / v5.entries.length)).toFixed(2);
const header = ['song_id', 'printed_number', 'source_numbers', 'title', 'artist', 'source_page',
  'source_column', 'legacy_reason', 'review_reason'];
const csvField = value => '"' + String(value ?? '').replace(/"/g, '""') + '"';
fs.writeFileSync(output, JSON.stringify({ ...v5, catalog_version: 'koke-songbook-v6', counts, entries }));
fs.writeFileSync(review, '\uFEFF' + [header.join(','), ...held.map(row => [
  row.id, row.original_number, row.source_numbers.join(' | '), row.title, row.artist, row.source_page,
  row.source_column, row.classification_reason, row.review_reason,
].map(csvField).join(','))].join('\r\n') + '\r\n');
console.log(JSON.stringify({
  songs: entries.length, references: v5.references.length, next_koke_number: v5.next_koke_number,
  before: v5.counts, after: counts, recovered,
  opm_visible_before: v5.counts.OPM, opm_visible_after: opmVisible(counts),
  coverage_before: coverage(v5.counts['Needs review']), coverage_after: coverage(held.length),
  distinct_performer_credits_reviewed: reviewedPerformers.size, newly_verified_performers_used: newlyUsed.size,
  decisions: Object.fromEntries(evidenceTotals),
  remaining_reasons: Object.fromEntries([...Map.groupBy(held, row => row.review_reason)].map(([key, rows]) => [key, rows.length])),
}, null, 2));
