import assert from "node:assert/strict";

export function* csvRecords(text) {
  const field = /(?:"((?:[^"]|"")*)"|([^",\r\n]*))(,|\r\n|[\r\n]|$)/y;
  while (field.lastIndex < text.length) {
    const row = [];
    let match;
    do {
      const offset = field.lastIndex;
      match = field.exec(text);
      assert(match, 'Invalid CSV near character ' + offset);
      row.push(match[1] === undefined ? match[2] : match[1].replaceAll('""', '"'));
    } while (match[3] === ',');
    yield row;
  }
}
export const key = value => value.normalize('NFKD').toLowerCase()
  .replace(/\p{M}/gu, '').replace(/&/g, 'and').replace(/[^\p{L}\p{N}]/gu, '');
const aliases = new Map(Object.entries({
  aizaseguerra: 'iceseguerra',
  cranberries: 'thecranberries',
  beatles: 'thebeatles',
  carpenters: 'thecarpenters',
  eagles: 'theeagles',
  francismagalona: 'francism',
  jurisfernandez: 'juris',
  juankarloslabajo: 'juankarlos',
  jklabajo: 'juankarlos',
  matchboxtwenty: 'matchbox20',
  newkidsontheblock: 'nkotb',
  keha: 'kesha',
  hillsongs: 'hillsongworship',
  theteeth: 'teeth',
  kingandcountry: 'forkingandcountry',
}).map(([variant, canonical]) => [key(variant), canonical]));
export const artistKey = value => aliases.get(key(value)) ?? key(value);
const feature = /(?:\s+|\s*[([]\s*)(?:feat(?:uring)?|ft)\.?\s+(.+)$/iu;
const karaokeSuffix = /\s*(?:[([]\s*(?:karaoke(?:\s+version)?|backing track|instrumental|with lyrics|original key)\s*[)\]]|\s+[-–—]\s+(?:karaoke(?:\s+version)?|with lyrics))$/iu;
const edition = /\s*(?:[([]|[-–—]\s*)(?:[^)\]]*\b(?:live|remix|acoustic|demo|re-?recorded|taylor['’]s version|radio edit|extended version|remaster(?:ed)?)\b[^)\]]*)[)\]]?\s*$/iu;
export function identity(title, artist, performerKey = artistKey) {
  const trimmedTitle = title.replace(karaokeSuffix, '').trim();
  const titleGuest = feature.exec(trimmedTitle);
  const artistGuest = feature.exec(artist);
  const lead = artistGuest ? artist.slice(0, artistGuest.index).trim() : artist;
  const song = (titleGuest ? trimmedTitle.slice(0, titleGuest.index) : trimmedTitle).trim();
  const guests = [titleGuest?.[1], artistGuest?.[1]]
    .filter(Boolean).flatMap(guest => guest.split(/,|\s+&\s+|\s+and\s+/iu))
    .map(performerKey).filter(Boolean);
  const leadKey = performerKey(lead);
  return {
    title: key(song),
    stem: key(song.replace(edition, '')),
    artist: leadKey,
    full: [key(song), leadKey, ...new Set(guests.sort())].join('\0'),
    displayTitle: trimmedTitle,
    lead,
  };
}

export function invalidProviderRecord(fields) {
  const [title, artist, providers] = fields.map(value => value.trim());
  return (fields.length !== 5 || !title || !artist || !providers ||
      /[\u0000-\u001f\ufffd]/.test(fields.join('')) ||
      /^(?:unknown|various artists|karaoke|not listed|n\/a|[-?]+)$/i.test(artist) ||
      /(?:\((?:tv series|film)\)|^the broken marriage vow$|^bakit labis kitang mahal$)/i.test(artist));
}

export function buildDuplicateIndex(base, songIdentity = identity) {
  const exact = new Map();
  const matchingTitle = new Map();
  const matchingArtist = new Map();
  const songsById = new Map(base.entries.map(song => [song.id, song]));
  const index = (map, value, song) => {
    if (!map.has(value)) map.set(value, []);
    map.get(value).push(song);
  };
  function remember(title, artist, number) {
    const song = { ...songIdentity(title, artist), number };
    if (song.artist) {
      if (!exact.has(song.full)) exact.set(song.full, song);
      index(matchingArtist, song.artist, song);
    }
    index(matchingTitle, song.stem, song);
  }
  for (const row of base.entries) {
    remember(row.title, row.artist, row.original_number);
    if (row.classification_performer) remember(row.title, row.classification_performer, row.original_number);
  }
  for (const reference of base.references) {
    const song = songsById.get(reference.song_id);
    if (song.title !== reference.title || song.artist !== reference.artist) {
      remember(reference.title, reference.artist, reference.original_number);
    }
    if (reference.recorded_title) {
      remember(reference.recorded_title, song.classification_performer ?? reference.artist, reference.original_number);
    }
  }

  function oneEdit(a, b) {
    if (Math.abs(a.length - b.length) > 1 || a === b) return false;
    if (a.length > b.length) [a, b] = [b, a];
    let start = 0;
    while (start < a.length && a[start] === b[start]) start++;
    if (a.length !== b.length) return a.slice(start) === b.slice(start + 1);
    return a.slice(start + 1) === b.slice(start + 1) ||
      (a[start] === b[start + 1] && a[start + 1] === b[start] &&
        a.slice(start + 2) === b.slice(start + 2));
  }
  function possibleMatch(song) {
    return (matchingTitle.get(song.stem) ?? []).find(previous =>
      !previous.artist || previous.artist === song.artist ||
      (Math.min(song.artist.length, previous.artist.length) >= 5 &&
        oneEdit(song.artist, previous.artist))) ??
      (matchingArtist.get(song.artist) ?? []).find(previous =>
        Math.min(song.stem.length, previous.stem.length) >= 7 &&
        oneEdit(song.stem, previous.stem));
  }
  return { exact, remember, possibleMatch };
}
