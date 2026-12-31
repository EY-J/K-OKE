import assert from 'node:assert/strict';
import fs from 'node:fs';
import { artistKey, identity } from './import-rules.mjs';

const categories = new Set(['OPM', 'International']);
const jointCredit = /\s+(?:&|and|with|x|vs\.?)\s+|,\s+/iu;
const registryPath = new URL('./verified-artists.json', import.meta.url);

export function loadArtistRegistry({ includeLegacy = true, includeExtended = true } = {}) {
  const base = JSON.parse(fs.readFileSync(registryPath, 'utf8'));
  if (!includeLegacy) return base;
  const legacy = JSON.parse(fs.readFileSync(new URL('./verified-legacy-artists.json', import.meta.url), 'utf8'));
  const extended = includeExtended
    ? JSON.parse(fs.readFileSync(new URL('./verified-extended-artists.json', import.meta.url), 'utf8'))
    : [];
  const names = new Map(base.map(performer => [artistKey(performer.name), performer]));
  for (const performer of [...legacy, ...extended]) {
    const key = artistKey(performer.name);
    const prior = names.get(key);
    if (!prior) {
      names.set(key, performer);
      continue;
    }
    assert.equal(prior.category, performer.category, 'Conflicting registry entry: ' + performer.name);
    names.set(key, {
      ...prior,
      aliases: [...new Set([...(prior.aliases ?? []), ...(performer.aliases ?? [])])],
      sources: [...new Set([...prior.sources, ...performer.sources])],
    });
  }
  return [...names.values()];
}

// Artist decisions are assembled at import time from the installed catalog
// baseline and a local, sourced registry. Full group credits take precedence
// over splitting a collaboration into individual artists.
export function createArtistClassifier(base, verified = loadArtistRegistry()) {
  const names = new Map();
  const records = new Map();
  for (const performer of verified) {
    const canonical = artistKey(performer.name);
    assert(canonical && categories.has(performer.category));
    assert(performer.sources?.length && !records.has(canonical), 'Invalid or repeated performer entry');
    records.set(canonical, performer);
    for (const name of [performer.name, ...(performer.aliases ?? [])]) {
      const alias = artistKey(name);
      assert(!names.has(alias) || names.get(alias) === canonical, 'Conflicting artist alias: ' + name);
      names.set(alias, canonical);
    }
  }

  const performerKey = artist => names.get(artistKey(artist)) ?? artistKey(artist);
  const songIdentity = (title, artist) => identity(title, artist, performerKey);
  const existing = new Map();
  for (const row of base.entries) {
    if (!categories.has(row.category)) continue;
    const key = songIdentity(row.title, row.classification_performer ?? row.artist).artist;
    if (!key) continue;
    if (!existing.has(key)) existing.set(key, new Set());
    existing.get(key).add(row.category);
  }

  function classifyOne(artist) {
    const key = performerKey(artist);
    const prior = existing.get(key);
    const verified = records.get(key);
    if (prior?.size > 1 || (prior && verified && !prior.has(verified.category))) {
      return { reason: 'Conflicting performer evidence' };
    }
    if (prior) return { category: [...prior][0], evidence: [], performers: [key], reason: 'Established catalog performer classification' };
    if (verified) return { category: verified.category, evidence: [key], performers: [key], reason: 'Verified performer registry' };
    return { reason: 'Performer classification not established' };
  }

  function classify(title, artist) {
    const lead = songIdentity(title, artist).lead;
    const credit = classifyOne(lead);
    if (credit.category || credit.reason !== 'Performer classification not established') return credit;
    const parts = lead.split(jointCredit);
    if (parts.length === 1) return credit;
    const decisions = parts.map(classifyOne);
    if (decisions.some(decision => !decision.category)) {
      return { reason: 'One or more joint performer credits are unresolved' };
    }
    const category = decisions[0].category;
    if (decisions.some(decision => decision.category !== category)) {
      return { reason: 'Joint performers have different classifications' };
    }
    return {
      category,
      evidence: [...new Set(decisions.flatMap(decision => decision.evidence))],
      performers: [...new Set(decisions.flatMap(decision => decision.performers))],
      reason: 'Verified shared classification of joint performers',
    };
  }

  return { classify, songIdentity, performerKey, existing, records };
}
