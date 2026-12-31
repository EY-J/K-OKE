// node merge-additions.mjs <v2.json> <additions.json> <active.json> <review.json>
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import fs from 'node:fs';

const [basePath, additionsPath, assetPath, reviewPath] = process.argv.slice(2);
assert(basePath && additionsPath && assetPath && reviewPath);
const read = path => JSON.parse(fs.readFileSync(path, 'utf8').replace(/^\uFEFF/, ''));
const base = read(basePath);
const candidates = read(additionsPath);
assert.equal(base.catalog_version, 'platinum-p59-v2');
assert.equal(base.entries.length, 7637);
assert.equal(base.references.length, 7646);
assert.equal(candidates.length, 858);

const normalize = value => value.normalize('NFKD').replace(/\p{M}/gu, '')
  .toLowerCase().replace(/&/g, 'and').replace(/[^a-z0-9]/g, '');
// Compare common performer spellings without altering the printed metadata.
const aliases = new Map([
  ['thecarpenters', 'carpenters'], ['theteeth', 'teeth'],
  ['jurisfernandez', 'juris'], ['mitoyyonting', 'mitoy'],
  ['francismagalona', 'francism'], ['iceseguerra', 'aizaseguerra'],
  ['matchboxtwenty', 'matchbox20'], ['newkidsontheblock', 'nkotb'],
  ['thecranberries', 'cranberries'], ['eagles', 'theeagles'],
  ['spandau', 'spandauballet'], ['mymp', 'makeyourmommaproud'],
]);
const performerKey = value => {
  const key = normalize(value);
  return aliases.get(key) ?? key;
};
const songKey = row => row.artist.trim()
  ? [normalize(row.title), performerKey(row.artist)].join('\0')
  : null;
const numberKey = value => value.replace(/^0+(?=\d)/, '');

const categories = new Map();
function rememberArtist(artist, category) {
  const key = performerKey(artist);
  if (!categories.has(key)) categories.set(key, new Set());
  categories.get(key).add(category);
}
for (const row of base.entries) {
  if (['OPM', 'International'].includes(row.category)) {
    rememberArtist(row.artist, row.category);
  }
}
// Editorial performer classifications, including English-language OPM. Keep
// unidentified acts and entries requiring regional classification for review.
const opm = `Urbandub|Keno|Jose Mari Chan|Jessa Lopez|Herbert Colanggo|Jimmy Bondoc|Repablikan|Reo Brothers|James Reid|Backdraft|Myrus|Aiza Seguerra|Wolfgang|The Juans|Lea Dansalan|Aldrich Talonding|Asin|Juris|Never The Strangers|Angeline Quinto|Maja Salvador|KZ Tandingan|Six Part Invention|Vice Ganda|Sandwich|Darren Espanto|Jireh Lim|Mitoy Yonting|Jericho Rosales|Jason Dy|Typecast|Enchong Dee|Brownman Revival|Roel Cortez|Kim Chiu|Datu's Tribe|April Morning Skies|Leo Valdez|Edward Benosa|Morissette|Daniel Padilla|Glaiza De Castro|Talata|Kamikazee|Isabelle De Leon|Teeth|Janella Salvador|Siakol|Razorback|Toto Sorioso|Jolina Magdangal|Session Road|Rita Daniela|Rouge Band|Ebe Dancel|Donnalyn Bartolome|Tanya Markova|Susan Fuentes|Geneva Cruz|Gracenote|Lunar Lights|Side A|Akafellas|G2B Boys|Kathryn Bernardo|Charice|Orlando Sol|Dulce|Daryl Ong|Spongecola|The Youth|Aicelle Santos|Heber Bartolome|Introvoys|Victor Wood|Frencheska Farr|Ryzza Mae Dizon|Basilyo|Moira Dela Torre|Zaito|Orient Pearl|Beverly Caimen|M.Y.M.P.|Banda Ni Kleggy|FrancisM|Aldred Gatchalian|After Image|Nadine Lustre|Grin Department|Franco|Roxee B.|Bugoy Drilon|Boyfriends|Lara Maigue|Divo Bayer|Luigi D' Avola|Harana|Thor|Gimme 5|Xian Lim|Gary Granada|J Brothers|Join The Club|Tippy Dos Santos|Dong Abay|Quest|Marion Aunor|Lyca Gairanod|Kito Romualdez|Mojofly|1:43|Raymond Lauchengco|Kimpoy Feliciano|James Wright|Jovit Baldovino|Jennylyn Mercado|Yael Yuzon|Re-Animator|Miles Experience|Manilyn Reynes|Mayonnaise|Barbie's Cradle|Maris Racal|Joey Albert|Erectus|Camille Santos|Rye Sarmiento|Louie Heredia|Julian Trono|Alden Richards|Heart Evangelista|Greyhoundz`;
const international = `OMD|Plain White T's|Gloria Estefan|Kellie Pickler|Bobby Brackins|Big Time Rush|Ryan Cabrera|Matt Wertz|Toto|Carpenters|Nine Days|Karmin|Paramore|Chaka Khan|Simply Red|Jess Glynne|Meghan Trainor|Icona Pop|Ed Sheeran|Gin Blossoms|Imajin|Ja Rule|311|Kenny Chesney|5 Seconds of Summer|Silverchair|Nicki Minaj|Toni Braxton|Walk The Moon|Joe|Brian McKnight|3T|Braiden Wood|Christina Perri|Jack Johnson|Nick Jonas|Drake|Matchbox 20|Granger Smith|Jennifer Love Hewitt|The Cardigans|Iggy Azalea|Vertical Horizon|Dlow|Keyshia Cole|Lady Antebellum|Kris Allen|Sia|Goo Goo Dolls|Ambrosia|Wiz Khalifa|Little Mix|Imagine Dragons|Jason Derulo|Simple Plan|All Saints|Destiny's Child|Lana del Rey|George Duke|Ashlee Simpson|Sara Bareilles|The Doors|Deep Blue Something|Ben Folds Five|Sky Sailing|Echosmith|Jason Aldean|Cam|Bob Carlisle|The Weeknd|Karina Pasian|Zara Larsson|A1|Ne-Yo|The Vamps|OMI|The 1975|Parmalee|Mr. President|Darius|Rhett Miller|K7|Pharrell Williams|The Offspring|K Camp|Anne Murray|Boyz II Men|Dishwalla|Nelly|Savage Garden|Eric Church|Bananarama|Basia|Anna Kendrick|TLC|Fall Out Boy|Van Halen|Iyaz|Shakira|Maroon 5|Glee Cast|Gene Loves Jezebel|Dawin|Shirley Bassey|Johnny Hates Jazz|Paul Anka|Binocular|Jim Photoglo|Dashboard Confessional|Bring Me The Horizon|Brett Eldredge|The Penguins|Sigala|Eddy Grant|Kid Cudi|Rob Thomas|LFO|Five|John Legend|Keane|Sheryl Crow|2AM Club|Elle King|Bryson Tiller|Mandy Moore|Otis Redding|Eagle Eye Cherry|Sugar Ray|Candlebox|Five Finger Death Punch|Fiction Factory|Rachel Platten|Laura Branigan|Joe Cocker|Chris De Burgh|Kolohe Kai|Rich Homie Quan|Ariana Grande|Pauline Wilson|Trey Songz|Collective Soul|Kavana|Psy|Sheppard|J Balvin|Little Big Town|Milli Vanilli|Jerry Vale|Johnny Burnette|Blake Shelton|Keith Urban|Kendrick Lamar|Andy Grammer|Kula Shaker|Jordan Smith|Hari|NKOTB|The Pointer Sisters|Don Henley|A Teens|Tiffany|Belinda Carlisle|Florence Warner|Alessia Cara|Alesso|Avicii|Daya|Swinging Blue Jeans|iHeart Memphis|James Bay|Tori Kelly|Jay Z|Sam Hunt|Joy Enriquez|Chris Walker|Alice Cooper|Sky Ferreira|The Zombies|Marc Dorsey|Big Sean|Foreigner|Chicago|Anne Hathaway|Pistol Annies|Jana Kramer|Jim Croce|Incubus|Carly Rae Jepsen|Jack Jones|OK GO|Restless Heart|The Nolans|Sam Smith|Cutting Crew|Haim|Avery Wilson|Kenny Lattimore|Crystal Gayle|Chris Thompson|R. Kelly|Disturbed|Marlisa Punzalan|Fra Lippo Lippi|98 Degrees|Gino Vannelli|Ronnie Milsap|The Flirts|Luke Bryan|Weezer|Modjo|Jessie J|Idina Menzel|Cole Swindell|Magic|Rex Smith|Salt N Pepa|LeAnn Rimes|Windjammer|Laura Pausini|Everlast|Kenna|Beck|Redlight|Adam Levine|Luke Christopher|Peabo Bryson|Edison Lighthouse|Pebbles|Brenda Starr|Ellie Goulding|Kelsea Ballerini|Bad Company|Hailee Steinfeld|Billy Ocean|Red Hot Chili Peppers|Gary Jules|Muse|Joe Dolan|Keith Sweat|Alice In Chains|Rixton|Alter Bridge|Boston|Johnny Mathis|T-Wayne|Billy Preston|Sonia|Redfoo|Shayne Ward|Nate Ruess|Charlie Puth|Norah Jones|Steps|Dustin Lynch|Brantley Gilbert|Kid Rock|Paloma Faith|Andy Gibb|Against The Current|Auburn|Keith Anderson|Zayn|Bastille|Def Leppard|Emeli Sande|Lobo|UB40|DeBarge|Sixto Rodriguez|Breakfast Club|Anita Ward|Lawson|The B-52's|Hinder|Red Flag|Sublime|Fleur East|Olly Murs|Jake Miller|Judy Collins|Matthew Fischer|Zac Poor|Billy Ray Cyrus|Tracy Chapman|Us The Duo|Carrie Underwood|Don Williams|Audioslave|El Debarge|All Time Low|Blur|Eric Paslay|U2|Tim McGraw|Hilary Duff|Shawn Mendes|Twenty One Pilots|Jessica Sanchez|Inner Circle|Pizzicato Five|Lou Sern|Dr. Hook|Hozier|Scotch|Tove Lo|Lorde|David Castle|Chris Stapleton|Redgum|Ylvis|Free Movement|Aloe Blacc|Katie Melua|Karyn White|Norman Saleet|Fetty Wap|Eric Benet|Aztec Camera|Silento|Deep Purple|Vic Damone|Paula DeAnda|JoJo|Vanessa Carlton|Post Malone|Aretha Franklin|Connie Francis|New Edition|Roger Daltrey|Guns N' Roses|DJ Snake|Secondhand Serenade`;
for (const [artists, category] of [[opm, 'OPM'], [international, 'International']]) {
  for (const artist of artists.split('|')) rememberArtist(artist, category);
}

const entries = [...base.entries];
const references = [...base.references];
const pairs = new Set([...entries, ...references].map(songKey).filter(Boolean));
const numbers = Map.groupBy(references, row => numberKey(row.original_number));
const volumes = new Map([[61, 1], [64, 1], [67, 2], [69, 2], [73, 8]]);
const candidateNumbers = Map.groupBy(candidates, row => numberKey(row.number));
const review = { duplicates: [], number_conflicts: [], manual_review: [] };
const idFor = (type, row) => createHash('sha256')
  .update(['platinum-p-series', type, row.volume, row.number].join('\0'))
  .digest('hex').slice(0, 24);
for (const row of candidates) {
  assert.match(row.number, /^\d{4,5}$/);
  assert(row.title.trim() && row.artist.trim());
  assert(Number.isInteger(row.page) && row.page >= 1 && row.page <= volumes.get(row.volume));
  const key = numberKey(row.number);
  const pair = songKey(row);
  if ((numbers.get(key) ?? []).some(previous => songKey(previous) !== pair) ||
      candidateNumbers.get(key).some(candidate => songKey(candidate) !== pair)) {
    review.number_conflicts.push(row);
    continue;
  }
  if (pairs.has(pair)) {
    review.duplicates.push(row);
    continue;
  }
  const classifications = categories.get(performerKey(row.artist));
  if (classifications?.size !== 1) {
    review.manual_review.push({
      ...row,
      reason: classifications ? 'Conflicting performer classifications'
        : 'Confirm performer identity or OPM, International, or regional classification',
    });
    continue;
  }
  const [category] = classifications;
  const id = idFor('song', row);
  const referenceId = idFor('reference', row);
  const printed = {
    original_number: row.number,
    title: row.title,
    artist: row.artist,
    source_volume: row.volume,
    source_page: row.page,
    // The supplied index has a single column. PDF column details are absent.
    source_column: 1,
  };
  entries.push({
    id, ...printed, category, classification_reason: 'Performer classification',
    source_numbers: [row.number], source_row_ids: [referenceId],
  });
  const reference = {id: referenceId, song_id: id, ...printed};
  references.push(reference);
  numbers.set(key, [reference]);
  pairs.add(pair);
}

const counts = Object.fromEntries(Object.keys(base.counts)
  .map(category => [category, entries.filter(row => row.category === category).length]));
const added = entries.length - base.entries.length;
const summary = {
  original_songs: base.entries.length,
  candidates: candidates.length,
  added,
  duplicates: review.duplicates.length,
  number_conflicts: review.number_conflicts.length,
  manual_review: review.manual_review.length,
  final_songs: entries.length,
  final_references: references.length,
  counts,
};
assert.equal(added + summary.duplicates + summary.number_conflicts + summary.manual_review, candidates.length);
assert.equal(new Set(entries.map(row => row.id)).size, entries.length);
assert.equal(new Set(references.map(row => row.id)).size, references.length);
assert.deepEqual(entries.slice(0, base.entries.length), base.entries);
assert.deepEqual(references.slice(0, base.references.length), base.references);

fs.writeFileSync(assetPath, JSON.stringify({
  ...base,
  catalog_version: 'platinum-p-series-v3',
  addition_pages_by_volume: Object.fromEntries(volumes),
  raw_count: references.length,
  unique_count: entries.length,
  counts,
  entries,
  references,
}));
fs.writeFileSync(reviewPath, JSON.stringify({summary, ...review}, null, 2) + '\n');
console.log(JSON.stringify(summary));
