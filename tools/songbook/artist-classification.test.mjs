import assert from 'node:assert/strict';
import test from 'node:test';
import { createArtistClassifier } from './artist-classification.mjs';
import { buildDuplicateIndex, invalidProviderRecord } from './import-rules.mjs';

const sources = ['https://www.wikidata.org/wiki/Q5'];
const registry = [
  { name: 'José Cruz', aliases: ['J. Cruz'], category: 'OPM', sources },
  { name: 'Léa King', category: 'International', sources },
  { name: 'River & Dawn', category: 'International', sources },
  { name: 'Country Conflict', category: 'OPM', sources },
];
const base = {
  entries: [
    { title: 'Local song', artist: 'Local Artist', category: 'OPM', original_number: '0001' },
    { title: 'Prior song', artist: 'Country Conflict', category: 'International', original_number: '0002' },
    { title: 'The same title', artist: 'Léa King', category: 'International', original_number: '0003' },
    { title: 'Uncredited song', artist: '', category: 'Needs review', original_number: '0004' },
    { title: 'Scoped credit', artist: 'Ambiguous', classification_performer: 'José Cruz', category: 'OPM', original_number: '0005' },
  ],
  references: [],
};
const registryLookup = createArtistClassifier(base, registry);

test('uses catalog evidence and normalized verified credits while holding conflicts and unknown artists', () => {
  const classify = artist => registryLookup.classify('An English title', artist);
  assert.equal(classify('Local Artist').category, 'OPM');
  assert.equal(classify('JOSE CRUZ').category, 'OPM');
  assert.equal(classify('J. CRUZ').category, 'OPM');
  assert.equal(classify('Le\u0301a King').category, 'International');
  assert.equal(classify('Country Conflict').category, undefined);
  assert.equal(classify('Unknown Artist').category, undefined);
  assert.equal(classify('Ambiguous').category, undefined);
});

test('respects the lead on featured credits, exact group names, and joint-credit ambiguity', () => {
  const classify = artist => registryLookup.classify('Track', artist);
  assert.equal(classify('José Cruz feat. Léa King').category, 'OPM');
  assert.equal(classify('River and Dawn').category, 'International');
  assert.equal(classify('José Cruz & Local Artist').category, 'OPM');
  assert.equal(classify('José Cruz & Léa King').category, undefined);
  assert.equal(classify('José Cruz & Unknown Artist').category, undefined);
});

test('retains duplicate and invalid-credit checks and permits clearly different named artists', () => {
  const { songIdentity } = registryLookup;
  const index = buildDuplicateIndex(base, songIdentity);
  assert.equal(index.exact.get(songIdentity('The same title', 'LEA KING').full).number, '0003');
  assert.equal(index.possibleMatch(songIdentity('The same title', 'José Cruz')), undefined);
  assert.equal(index.possibleMatch(songIdentity('Uncredited song', 'José Cruz')).number, '0004');
  assert.equal(index.exact.get(songIdentity('Scoped credit', 'J. Cruz').full).number, '0005');
  assert.equal(invalidProviderRecord(['Song', 'Show (film)', 'Provider', '', '']), true);
  assert.equal(invalidProviderRecord(['Song', '   ', 'Provider', '', '']), true);
  assert.equal(invalidProviderRecord(['Song', 'José Cruz', 'Provider', '', '']), false);
});
