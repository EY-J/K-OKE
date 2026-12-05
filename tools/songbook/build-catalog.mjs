// node build-catalog.mjs <text-items.json> <catalog-asset.json>
// Public categories use narrow editorial rules; uncertain source rows remain private.
import fs from 'node:fs';
import crypto from 'node:crypto';
const [input, output] = process.argv.slice(2);
if (!input || !output) throw Error('Expected positioned text JSON and output asset');
const pages = JSON.parse(fs.readFileSync(input, 'utf8'));
if (pages.length !== 78) throw Error('All 78 pages are required');
const columns = [
  {start:15, number:124, numberEnd:145, artist:160, end:210},
  {start:212, number:321, numberEnd:342, artist:357, end:407},
  {start:409, number:518, numberEnd:539, artist:555, end:612},
];
const clean = parts => parts.join(' ').replace(/\s+/g, ' ').trim();
const rows = [];
for (const page of pages) for (let c = 0; c < 3; c++) {
  const col = columns[c];
  let title = [], row;
  const flush = () => {if (row) {row.artist = clean(row.artist); rows.push(row); row = undefined;}};
  for (const item of page.items) {
    if (item.y < 36 || item.y > 744) continue;
    if (item.x >= col.start && item.x < col.number - 1) {
      if (/^(?:[A-Z]|0~9)$/.test(item.text) && item.x > col.start + 30) continue;
      if (row) flush();
      title.push(item.text);
    } else if (item.x >= col.number && item.x < col.numberEnd && /^\d{4,5}$/.test(item.text)) {
      if (row) throw Error(`Unexpected second number on page ${page.page}`);
      row = {number:item.text, title:clean(title), artist:[], page:page.page, column:c+1};
      title = [];
    } else if (item.x >= col.artist && item.x < col.end && row) row.artist.push(item.text);
  }
  flush();
}
if (rows.length !== 7646 || rows.some(row => !row.title)) throw Error(`Extraction audit failed: ${rows.length} rows`);

// These performer sets are conservative editorial screens, not YouTube-video approval.
const opm = new Set(`Eraserheads|Eraser Heads|Parokya Ni Edgar|Rivermaya|Ogie Alcasid|Regine Velasquez|Sarah Geronimo|Vhong Navarro|Aegis|April Boy Regino|Freddie Aguilar|Gary Valenciano|Janno Gibbs|Jaya|Jose Mari Chan|Kamikazee|Kitchie Nadal|Kyla|Lea Salonga|Martin Nievera|Nina|Orange And Lemons|Piolo Pascual|Rico Blanco|Rocksteddy|Sam Milby|Sponge Cola|Sugarfree|Toni Gonzaga|Yeng Constantino|Zsa Zsa Padilla|Bamboo|Callalily|Cueshe|Donna Cruz|Hale|Imago|Itchyworms|Jed Madela|Karylle|Mark Bautista|Moira Dela Torre|Noel Cabangon|Pops Fernandez|Renz Verano|Sharon Cuneta|Sitti|South Border|Vina Morales|Yano|Zelle|6cyclemind|Basil Valdez|Christian Bautista|Cinderella|Daryl Ong|Eddie Peregrina|Gloc-9|Hajji Alejandro|Hotdog|James Reid|Julie Anne San Jose|KZ Tandingan|Lani Misalucha|Marco Sison|Michael Pangilinan|Morissette|Nora Aunor|Pupil|Randy Santiago|Rey Valera|Rodel Naval|Sampaguita|Sheryn Regis|Silent Sanctuary|Tanya Markova|The Dawn|The Juans|This Band|TJ Monterde|True Faith|Up Dharma Down|VST And Co|Willie Revillame`.toLowerCase().split('|'));
const international = new Set(`The Beatles|Beatles|Elvis Presley|Frank Sinatra|Madonna|Britney Spears|Adele|Aerosmith|Air Supply|Alanis Morissette|Alicia Keys|Amy Winehouse|Andy Williams|Ariana Grande|Avril Lavigne|Backstreet Boys|Bee Gees|Beyonce|Billy Joel|Bon Jovi|Bruno Mars|Bryan Adams|Celine Dion|Christina Aguilera|Coldplay|David Bowie|Demi Lovato|Ed Sheeran|Elton John|Eminem|Eric Clapton|Fleetwood Mac|Foo Fighters|George Michael|Green Day|Guns N Roses|Jason Mraz|John Legend|John Lennon|John Mayer|Justin Bieber|Justin Timberlake|Katy Perry|Kelly Clarkson|Kenny Rogers|Lady Gaga|Linkin Park|Lionel Richie|Mariah Carey|Michael Jackson|Miley Cyrus|Neil Diamond|One Direction|Pink|Queen|Rihanna|Rod Stewart|Sam Smith|Sia|Taylor Swift|The Carpenters|The Cranberries|Cranberries|The Eagles|The Police|The Script|The Weeknd|U2|Usher|Westlife|Whitney Houston|ABBA|AC/DC|Akon|America|Bangles|Prince|Barbra Streisand|Bob Dylan|Bob Marley|Boyzone|Chris Brown|Craig David|Duran Duran|Eagles|Enrique Iglesias|Faith Hill|Gloria Gaynor|James Blunt|James Taylor|Janet Jackson|Jennifer Lopez|Jessie J|John Denver|Journey|Kelis|Laura Pausini|Maroon 5|Metallica|Michael Buble|Nat King Cole|Nickelback|Olivia Newton-John|Owl City|Phil Collins|R.E.M.|Selena Gomez|Shania Twain|Stevie Wonder|The Corrs|Tina Turner|Tom Jones|Train|Wham`.toLowerCase().split('|'));
const filipinoWords = /\b(?:ako|akin|aking|ang|araw|ay|bahay|bakit|bibo|buhay|bukas|dahil|gabi|hindi|ikaw|isang|iyo|iyong|ka|kahit|kailan|kami|kapag|kasama|kita|ko|kubo|kung|lang|mahal|minsan|mo|muli|na|nang|ng|pag|pagibig|paano|para|puso|sa|saan|sana|si|tayo|totoy|tunay|walang|yaman)\b/i;
const countsByNumber = new Map();
const exactCounts = new Map();
for (const row of rows) {
  countsByNumber.set(row.number, (countsByNumber.get(row.number) ?? 0)+1);
  const key = `${row.number}\0${row.title}\0${row.artist}`;
  exactCounts.set(key, (exactCounts.get(key) ?? 0)+1);
}
const entries = rows.map(row => {
  const duplicateNumber = countsByNumber.get(row.number) > 1;
  const duplicateExact = exactCounts.get(`${row.number}\0${row.title}\0${row.artist}`) > 1;
  const regionalText = `${row.title} ${row.artist}`;
  const excludedVisayan = /\b(?:visayan|bisaya|cebuano|bisrock)/i.test(regionalText);
  const excludedIlocano = /\b(?:ilocano|ilokano)\b/i.test(regionalText);
  const suspectText = /\d/.test(row.artist) || /\d[a-z]|[a-z]\d/i.test(row.title);
  let status = excludedVisayan ? 'excluded_visayan' : excludedIlocano ? 'excluded_ilocano' : 'needs_review';
  let category = null;
  if (!excludedVisayan && !excludedIlocano && row.artist && !duplicateNumber && !duplicateExact && !suspectText) {
    if (opm.has(row.artist.toLowerCase()) && filipinoWords.test(row.title)) {status='included'; category='OPM';}
    else if (international.has(row.artist.toLowerCase()) && !filipinoWords.test(row.title)) {status='included'; category='International';}
  }
  const id = crypto.createHash('sha256').update(`platinum-p59\0${row.page}\0${row.column}\0${row.number}\0${row.title}\0${row.artist}`).digest('hex').slice(0,24);
  const reason = excludedVisayan || excludedIlocano ? 'Explicit regional source label' : duplicateNumber ? 'Source number collision' : !row.artist ? 'Missing source artist' : suspectText ? 'Source text anomaly' : category ? 'Conservative performer and language screen' : 'Classification needs independent review';
  return {id, original_number:row.number, title:row.title, artist:row.artist, category, source_page:row.page, source_column:row.column, status, reason};
});
const counts = {OPM:entries.filter(e=>e.category==='OPM').length, International:entries.filter(e=>e.category==='International').length, excluded_visayan:entries.filter(e=>e.status==='excluded_visayan').length, excluded_ilocano:entries.filter(e=>e.status==='excluded_ilocano').length, needs_review:entries.filter(e=>e.status==='needs_review').length};
const result = {catalog_version:'platinum-p59-v1', source_volume:'Platinum Karaoke P-Series Volume 59', source_pages:78, counts, duplicate_numbers:[...countsByNumber].filter(([,n])=>n>1).map(([number])=>number), exact_duplicates:[...exactCounts].filter(([,n])=>n>1).length, entries};
fs.writeFileSync(output, JSON.stringify(result));
console.log(JSON.stringify({total:entries.length, counts, duplicate_numbers:result.duplicate_numbers, exact_duplicates:result.exact_duplicates}));
