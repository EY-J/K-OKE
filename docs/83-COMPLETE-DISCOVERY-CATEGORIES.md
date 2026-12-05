# Phase 10.6 — Complete discovery categories and launch rotation

**Later UI and selection update (2026-11-25):** Discover now selects five entries per existing category and uses a manually swiped sliding carousel without automatic rotation. The four-entry and timed-rotation details below are historical; see [the current implementation](92-DISCOVER-SLIDING-CAROUSEL-AND-FIVE-PICKS.md).

## Scope and evidence

Discover Songs draws from reviewed **metadata entries in the existing Platinum Volume 59 index**. The source catalog supplies the original printed number, title, artist and broad category. Explicit stable-ID mappings in `discovery_classifications.dart` supply the narrower category and a popular, curated or discovery tier. A recommendation does **not** approve a YouTube video: tapping one opens the existing karaoke-focused search; the user separately chooses a result before any V2 queue command.

The nine category pools contain 70 mappings to 63 distinct catalog IDs; each of the seven formerly empty categories has 7–9 real entries. Four entries appear per category on a fresh Home launch: three popular/curated and one discovery selection (27/9, or 75%/25%). Popular means documented recognition in a cited chart or established music source, not a claim of current trend. Curated means a checked, familiar genre/theme fit. Discovery selections provide variety. The actual title, artist and number shown to users remain the imported catalog values, including its source spelling and occasional incomplete artist fields.

| Category | Reviewed catalog pool (P = popular, C = curated, D = discovery) |
| --- | --- |
| OPM Favorites | Ang Huling El Bimbo (P); Basang-Basa Sa Ulan (C); Bituing Walang Ningning (C); Totoy Bibo (C); Araw Gabi (C); Bahay Kubo — Hale (D); Awit Ng Kabataan (D) |
| International Hits | Bohemian Rhapsody (P); Billie Jean (P); Bad Romance (P); I Will Survive (C); Zombie (C); My Way (C); Yellow (D); Love Me Tender (D) |
| Love Songs | Love Is All Around (P); (Everything I Do) I Do It For You (P); I Will Always Love You — Whitney Houston (P); My Heart Will Go On (P); I Don't Want To Miss A Thing (C); Bleeding Love (C); A Love Song (D); A Very Special Love (D) |
| Duets | I Got You Babe (P); Beauty And The Beast (P); Ebony And Ivory (P); The Boy Is Mine (P); I Finally Found Someone (C); After All (D); Endless Love (D) |
| 80s & 90s Classics | Take On Me (P); Billie Jean (P); Wonderwall (P); Smells Like Teen Spirit (P); Iris (P); Don't Stop Believin (C); Livin' On A Prayer (C); 1999 (D) |
| Pop & Rock | Bad Romance (P); Smells Like Teen Spirit (P); Wonderwall (P); Yellow (C); Ang Huling El Bimbo (C); Bohemian Rhapsody (C); Narda (D); Jailhouse Rock (D) |
| Christmas Favorites | Last Christmas (P); White Christmas (P); Christmas Song — Nat King Cole (C); Christmas In Our Hearts (C); Jingle Bells (C); Silent Night (C); A Perfect Christmas (D); Feliz Navidad (D) |
| Worship Songs | Amazing Grace (P); God Is Good (C); Lead Me Lord (C); Celebrate Jesus Celebrate (C); What A Mighty God (C); Blessed Be The Name Of The Lord (D); I Will Bless The Lord (D) |
| Kids & Family | Mary Had A Little Lamb (C); Itsy Bitsy Spider (C); Bingo (C); Old Macdonald (C); Row Row Row Your Boat (C); Twinkle Little Star (C); Alphabet Song (D); Hickory Dickory Dock (D); London Bridge (D) |

The code holds an evidence reference for **each** mapping. The following sources underpin the classification and recognition review:

- Romantic hits: [Official Charts' best-selling love songs](https://www.officialcharts.com/chart-news/the-official-best-selling-love-songs-of-all-time__13786/).
- Duets: [Official Charts on Sonny & Cher](https://www.officialcharts.com/chart-news/youre-my-number-1-valentine-couples-of-pop-past-and-present__8105/), [Disney songs](https://www.officialcharts.com/chart-news/the-biggest-disney-songs-on-the-uk-singles-chart__18515/), and the individual listings for [Ebony and Ivory](https://www.officialcharts.com/songs/paul-mccartney-and-stevie-wonder-ebony-and-ivory/), [I Finally Found Someone](https://www.officialcharts.com/songs/barbra-streisand-and-bryan-adams-i-finally-found-someone/), [The Boy Is Mine](https://www.officialcharts.com/songs/brandy-and-monica-the-boy-is-mine/) and [Endless Love](https://www.grammy.com/songs/endless-love-single/). These confirm duet recordings rather than inferring from an ampersand in the catalog.
- Original era: [Official Charts' 70s–90s list](https://www.officialcharts.com/chart-news/the-top-300-most-streamed-songs-from-the-70s-80s-and-90s-revealed/) and [Grammy's 1982 reference for Prince's 1999](https://www.grammy.com/news/juanes-takes-us-back-1999-princes-honor-lets-go-crazy-grammy-salute-prince/). The category does not infer age from musical style.
- Genre: [Grammy on Bad Romance](https://www.grammy.com/songs/bad-romance/), [Nirvana](https://www.grammy.com/artists/nirvana/8026/), [Coldplay's Yellow](https://www.grammy.com/songs/yellow/), [Official Charts on Wonderwall/Britpop](https://www.officialcharts.com/chart-news/wonderwall-by-oasis-leads-the-uk-s-official-top-50-best-selling-britpop-songs__30860/), and [Billboard Philippines on Narda/Pinoy rock](https://billboardphilippines.com/editorial-picks/curated/20-of-the-hottest-filipino-rock-songs-of-the-2000s-rivermaya-sandwich-sugarfree-typecast-rico-blanco/).
- Seasonal and worship: [Official Charts' Christmas chart](https://www.officialcharts.com/chart-news/official-most-streamed-christmas-songs/), [Billboard Philippines on Jose Mari Chan](https://billboardphilippines.com/music/rediscover/jose-mari-chan-before-christmas/), [Don Moen's worship catalog](https://store.donmoen.com/products/god-is-good-worship-with-don-moen), [Billboard Philippines on Gary Valenciano](https://billboardphilippines.com/music/reviews/gary-valencianos-pure-energy-one-last-time-concert-is-the-perfect-capstone-to-his-four-decades-in-the-industry-review/), and [Hymnary on Amazing Grace](https://hymnary.org/search?qu=Amazing+Grace).
- Children's repertoire: [Library of Congress on nursery rhymes](https://blogs.loc.gov/teachers/2023/08/heaps-of-fun-games-rhymes-and-riddles-in-the-librarys-collections/), its [Mary Had a Little Lamb record](https://www.loc.gov/resource/rbc.2015juv17858/?st=gallery), and [Smithsonian Folkways on Row Row Row Your Boat](https://folkways.si.edu/ella-jenkins/row-row-row-your-boat/michael-row-your-boat-ashore/canoe-song-medley/childrens/music/track/smithsonian).
- OPM and international recognition: [Billboard Philippines on Filipino karaoke](https://billboardphilippines.com/market/bottom-line/what-the-philippines-hot-100-chart-tells-us-about-filipino-karaoke-culture/) and the above Official Charts and Grammy references. Exact Platinum title/artist/number data come from [the full import report](76-COMPLETE-PLATINUM-SONGBOOK-IMPORT.md).

Some printed artist fields are imperfect (`Roos & Ritchie`, `Paul Mccartney & Stevie`, or blank on `Row Row Row Your Boat`). This phase preserves them rather than silently rewriting the source. Source-index recommendations do not prove that a particular online karaoke upload exists or is currently embeddable.

## Selection and persistence

SQLite schema 13 adds an anonymous launch sequence and per-song exposure history (`last_launch`, `shown_count`). A single transaction chooses all categories, updates the sequence, and records the 36 selected stable IDs. An in-memory set prevents the same **catalog ID** appearing twice across categories in one launch; recordings by different artists remain distinct. The narrow overlapping Pop & Rock pool is allocated first, without changing visible category order. Each category takes three popular/curated entries and one discovery entry when eligible. Selection favors never-shown entries; after exhaustion it prefers entries absent from the previous launch and with lower exposure counts. Within that eligible pool, weighted random choice favors popular, then curated, then discovery, with a small boost for local accepted queue additions. Local usage is not represented as a global trend.

Home requests this selection once during initialization. Widget rebuilds, carousel movement, Songbook/Remote/Queue/Connection navigation, search overlay and background/resume do not generate another selection. The existing nine-second carousel, swipe and pause behavior are unchanged. Selection still opens karaoke search with the catalog title and artist; it never automatically queues a YouTube video.

## Files changed

- `mobile_app/lib/songbook/discovery_classifications.dart` (new): reviewed ID pools, tier and evidence mappings.
- `mobile_app/lib/songbook/song_discovery.dart`: weighted launch selection, uniqueness and exposure history.
- `mobile_app/lib/catalog/migration_013.dart` (new), `migration_001.dart`, `catalog_database.dart`: schema 13 create/upgrade path.
- `mobile_app/lib/main.dart`: load recommendations once per Home launch; preserve them through interaction.
- `mobile_app/test/songbook/song_discovery_test.dart`, `test/discovery_home_test.dart`: catalog, launch, history and UI regressions.
- `mobile_app/test/catalog/catalog_migration_002_test.dart`, `catalog_repository_test.dart`, `test/songbook/songbook_phase9_test.dart`: schema-version expectations.
- `docs/04-DATABASE-DESIGN.md`, this report, `PROJECT_STATUS.md`, `CHANGELOG.md`: documentation.

## Verification and limits

| Check | Result |
| --- | --- |
| Focused discovery tests | PASS, five tests across two files |
| Full Flutter suite (`flutter test --no-pub --reporter expanded`) | PASS, 81 tests |
| Flutter analysis (`flutter analyze --no-pub`) | PASS, no issues |
| Key-safe mobile debug build (`tools/build-mobile-with-youtube.ps1`) | PASS |

APK: `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`. It was **not installed**. Live phone layout/rotation and remote YouTube availability remain to be checked after installation. The catalog provides no global popularity feed; recommendations use documented recognition and local exposure only. TV source, V2 protocol and queue/playback authority were not changed.
