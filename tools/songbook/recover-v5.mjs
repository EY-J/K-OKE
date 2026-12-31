// node recover-v5.mjs <v4.json> <review.csv> <v5.json> <unresolved.csv>
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { createArtistClassifier, loadArtistRegistry } from './artist-classification.mjs';
import { artistKey, buildDuplicateIndex, csvRecords, identity, invalidProviderRecord } from './import-rules.mjs';

const [basePath, reviewPath, outputPath, unresolvedPath] = process.argv.slice(2);
assert(basePath && reviewPath && outputPath && unresolvedPath);
assert.equal(new Set([basePath, reviewPath, outputPath, unresolvedPath].map(file => path.resolve(file).toLowerCase())).size, 4);
const readJson = file => JSON.parse(fs.readFileSync(file, 'utf8'));
const base = readJson(basePath);
assert.equal(base.catalog_version, 'koke-songbook-v4');
assert.equal(base.entries.length, 16777);
assert.equal(base.references.length, 16786);
const platinum = readJson(new URL('./additions-review.json', import.meta.url));
const priority = readJson(new URL('./priority-audit.json', import.meta.url));
const reviewedCredits = readJson(new URL('./v5-track-credits.json', import.meta.url));
const classifier = createArtistClassifier(base, loadArtistRegistry({ includeLegacy: false }));
const duplicateIndex = buildDuplicateIndex(base, classifier.songIdentity);
const entries = [...base.entries];
const references = [...base.references];
const claimed = new Map(references.map(row => [Number(row.original_number), row]));
let nextNumber = base.next_koke_number;
assert(Number.isInteger(nextNumber) && nextNumber > Math.max(...claimed.keys()));

const header = 'source,source_record,platinum_volume,platinum_page,printed_number,title,artist,karaoke_providers,chart_markets,listed_language,disposition,exclusion_reason,possible_existing_number,possible_existing_title,possible_existing_artist,other_artist_same_title_count,review_needed'.split(',');
const parsed = csvRecords(new TextDecoder('utf-8', { fatal: true }).decode(fs.readFileSync(reviewPath)));
assert.deepEqual(parsed.next().value, header);

const platinumSource = 'Platinum P-Series';
const prioritySource = 'Karaoke Priority';
const provenanceKey = (source, id) => source + ':' + id;
const holds = new Map();
for (const row of platinum.manual_review) {
  holds.set(provenanceKey(platinumSource, row.number), { ...row, disposition: 'classification missing' });
}
for (const row of [...priority.manual_review, ...priority.invalid]) {
  const disposition = row.possible_existing_number ? 'possible catalog match'
    : priority.invalid.includes(row) ? 'invalid performer metadata' : 'classification missing';
  holds.set(provenanceKey(prioritySource, row.record), { ...row, disposition });
}
assert.equal(holds.size, 5026);
const unresolved = [];
const excludedDuplicates = [];
const reviewedPerformers = new Set();
const usedNewArtists = new Map();
const recovered = {};
const idFor = (source, type, ...parts) => createHash('sha256').update([source, type, ...parts].join('\0')).digest('hex').slice(0, 24);
const hold = (candidate, reason, existingNumber = '') => {
  const current = existingNumber ? claimed.get(Number(existingNumber)) : null;
  unresolved.push({
    ...candidate,
    current_reason: reason,
    matched_number: existingNumber,
    matched_title: current?.title ?? '',
    matched_artist: current?.artist ?? '',
  });
};

for (const fields of parsed) {
  assert.equal(fields.length, header.length);
  const candidate = Object.fromEntries(header.map((name, index) => [name, fields[index]]));
  const isPlatinum = candidate.source === platinumSource;
  const key = provenanceKey(candidate.source, isPlatinum ? candidate.printed_number : candidate.source_record);
  const prior = holds.get(key);
  assert(prior, 'Unexpected or repeated review row: ' + key);
  holds.delete(key);
  assert.equal(candidate.disposition, prior.disposition);
  assert.equal(candidate.title, prior.title);
  assert.equal(candidate.artist, prior.artist);
  assert.equal(candidate.exclusion_reason, prior.reason);
  if (isPlatinum) {
    assert.equal(candidate.platinum_volume, String(prior.volume));
    assert.equal(candidate.platinum_page, String(prior.page));
  } else {
    assert.equal(candidate.karaoke_providers, prior.providers);
    assert.equal(candidate.chart_markets, prior.markets);
    assert.equal(candidate.listed_language, prior.language);
  }
  if (prior.disposition === 'classification missing') {
    reviewedPerformers.add(artistKey(identity(prior.title, prior.artist).lead));
  }

  const credit = reviewedCredits[key];
  if (credit) {
    assert.equal(credit.originalTitle, prior.title);
    assert.equal(credit.originalArtist, prior.artist);
    assert(credit.artist && /^https:\/\//.test(credit.source));
  }
  const artist = credit && !isPlatinum ? credit.artist : prior.artist;
  const verifiedArtist = credit?.artist ?? artist;

  if (!isPlatinum && invalidProviderRecord([prior.title, artist, prior.providers, prior.markets, prior.language])) {
    hold(candidate, 'Verified performer credit still needed');
    continue;
  }

  const song = classifier.songIdentity(prior.title, verifiedArtist);
  if (!song.artist || !song.title) {
    hold(candidate, 'Title or performer is missing after normalization');
    continue;
  }
  // For a documented title spelling, check both spellings and retain the source title.
  const variants = [song];
  if (credit?.recordedTitle) variants.push(classifier.songIdentity(credit.recordedTitle, verifiedArtist));
  const exact = variants.map(variant => duplicateIndex.exact.get(variant.full)).find(Boolean);
  if (exact) {
    excludedDuplicates.push({ key, existing_number: exact.number, reason: 'Normalized title and credited performer already present' });
    continue;
  }
  const similar = variants.map(duplicateIndex.possibleMatch).find(Boolean);
  if (similar) {
    hold(candidate, similar.artist
      ? 'Possible alternate credit, edition, or spelling'
      : 'Same title as a legacy entry with no performer credit', similar.number);
    continue;
  }
  const decision = classifier.classify(prior.title, verifiedArtist);
  if (!decision.category) {
    hold(candidate, decision.reason);
    continue;
  }

  const number = isPlatinum ? prior.number : String(nextNumber);
  if (isPlatinum) {
    assert.match(number, /^\d{4,5}$/);
    assert(Number.isInteger(prior.page) && prior.page >= 1 && prior.page <= base.addition_pages_by_volume[prior.volume]);
  } else {
    assert(Number.isInteger(nextNumber) && nextNumber >= 100000 && nextNumber <= 999999);
  }
  if (claimed.has(Number(number))) {
    hold(candidate, 'Original song number already belongs to a catalog record', number);
    continue;
  }
  if (!isPlatinum) nextNumber++;
  const source = isPlatinum ? 'platinum-p-series' : 'koke';
  const numberParts = isPlatinum ? [prior.volume, number] : [number];
  const id = idFor(source, 'song', ...numberParts);
  const refId = idFor(source, 'reference', ...numberParts);
  const display = {
    original_number: number,
    title: isPlatinum ? prior.title : song.displayTitle,
    artist,
    ...(isPlatinum ? { source_volume: prior.volume } : {}),
    source_page: isPlatinum ? prior.page : 1,
    source_column: 1,
  };
  entries.push({
    id, ...display, category: decision.category, classification_reason: decision.reason,
    ...(artist !== verifiedArtist ? { classification_performer: verifiedArtist } : {}),
    source_numbers: [number], source_row_ids: [refId],
  });
  const reference = {
    id: refId, song_id: id, ...display,
    ...(!isPlatinum ? { source_record: prior.record } : {}),
    ...(prior.title !== display.title ? { source_title: prior.title } : {}),
    ...(artist !== prior.artist ? { source_artist: prior.artist } : {}),
    ...(credit?.recordedTitle ? { recorded_title: credit.recordedTitle } : {}),
    ...(credit ? { credit_source: credit.source } : {}),
  };
  references.push(reference);
  claimed.set(Number(number), reference);
  for (const variant of [display.title, ...(credit?.recordedTitle ? [credit.recordedTitle] : [])]) {
    duplicateIndex.remember(variant, verifiedArtist, number);
  }
  for (const performer of decision.evidence) {
    usedNewArtists.set(performer, classifier.records.get(performer).category);
  }
  recovered[prior.disposition] = (recovered[prior.disposition] ?? 0) + 1;
}

assert.equal(holds.size, 0, 'The review CSV is incomplete');
const counts = Object.fromEntries(Object.keys(base.counts).map(category => [
  category, entries.filter(row => row.category === category).length,
]));
const added = entries.length - base.entries.length;
assert.equal(added + unresolved.length + excludedDuplicates.length, 5026);
assert.equal(new Set([...entries, ...references].map(row => row.id)).size, entries.length + references.length);
assert.equal(entries.length + base.duplicates_consolidated, references.length);
const catalog = {
  ...base, catalog_version: 'koke-songbook-v5', next_koke_number: nextNumber,
  raw_count: references.length, unique_count: entries.length, counts, entries, references,
};
const unresolvedHeader = [...header, 'current_reason', 'matched_number', 'matched_title', 'matched_artist'];
const csvField = value => '"' + String(value).replaceAll('"', '""') + '"';
fs.writeFileSync(outputPath, JSON.stringify(catalog));
fs.writeFileSync(unresolvedPath, '\uFEFF' + [unresolvedHeader.join(','),
  ...unresolved.map(row => unresolvedHeader.map(field => csvField(row[field])).join(',')),
].join('\r\n') + '\r\n');
console.log(JSON.stringify({
  baseline: base.entries.length,
  unique_performer_credits_reviewed: reviewedPerformers.size,
  newly_classified_opm_performers_used: [...usedNewArtists.values()].filter(category => category === 'OPM').length,
  newly_classified_international_performers_used: [...usedNewArtists.values()].filter(category => category === 'International').length,
  recovered,
  added,
  still_excluded: unresolved.length + excludedDuplicates.length,
  confirmed_duplicates_in_review: excludedDuplicates.length,
  remaining_unresolved: unresolved.length,
  unresolved_reasons: Object.fromEntries([...Map.groupBy(unresolved, row => row.current_reason)].map(([reason, rows]) => [reason, rows.length])),
  original_confirmed_duplicates: priority.duplicates.length,
  new_duplicate_matches: excludedDuplicates,
  counts, references: references.length, total: entries.length,
  next_koke_number: nextNumber,
  asset_bytes: fs.statSync(outputPath).size,
}, null, 2));
