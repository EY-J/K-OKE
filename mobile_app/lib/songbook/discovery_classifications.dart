/// Reviewed, source-index metadata classifications. These IDs refer only to
/// the imported Platinum catalog; they never authorize a YouTube video.
enum DiscoveryTier { popular, curated, discovery }

class DiscoveryPick {
  const DiscoveryPick(this.id, this.tier, this.evidence);
  final String id;
  final DiscoveryTier tier;
  final String evidence;
}

class DiscoveryCategory {
  const DiscoveryCategory(
    this.name,
    this.description,
    this.sourceCategory,
    this.picks,
  );
  final String name;
  final String description;

  /// Existing broad PDF classification, when present. Null means the explicit
  /// per-ID mapping below is the only classification evidence.
  final String? sourceCategory;
  final List<DiscoveryPick> picks;
  bool get isDynamic => name == 'Trending Now';
}

const _catalog = 'docs/76-COMPLETE-PLATINUM-SONGBOOK-IMPORT.md';
const _pilot = 'docs/34-FIRST-KARAOKE-SONG-REVIEW.md';
const _opmRock =
    'https://billboardphilippines.com/music/news/the-eraserheads-receive-gawad-oblation-award-from-the-university-of-the-philippines-2024/';
const _opmKaraoke =
    'https://billboardphilippines.com/market/bottom-line/what-the-philippines-hot-100-chart-tells-us-about-filipino-karaoke-culture/';
const _intlEra =
    'https://www.officialcharts.com/chart-news/the-top-300-most-streamed-songs-from-the-70s-80s-and-90s-revealed/';
const _love =
    'https://www.officialcharts.com/chart-news/the-official-best-selling-love-songs-of-all-time__13786/';
const _duetSonny =
    'https://www.officialcharts.com/chart-news/youre-my-number-1-valentine-couples-of-pop-past-and-present__8105/';
const _duetDisney =
    'https://www.officialcharts.com/chart-news/the-biggest-disney-songs-on-the-uk-singles-chart__18515/';
const _duetEbony =
    'https://www.officialcharts.com/songs/paul-mccartney-and-stevie-wonder-ebony-and-ivory/';
const _duetFound =
    'https://www.officialcharts.com/songs/barbra-streisand-and-bryan-adams-i-finally-found-someone/';
const _duetBoy =
    'https://www.officialcharts.com/songs/brandy-and-monica-the-boy-is-mine/';
const _duetAfter = 'https://www.officialcharts.com/artist/11931/cher/';
const _duetEndless = 'https://www.grammy.com/songs/endless-love-single/';
const _eraPrince =
    'https://www.grammy.com/news/juanes-takes-us-back-1999-princes-honor-lets-go-crazy-grammy-salute-prince/';
const _popGaga = 'https://www.grammy.com/songs/bad-romance/';
const _rockNirvana = 'https://www.grammy.com/artists/nirvana/8026/';
const _rockOasis =
    'https://www.officialcharts.com/chart-news/wonderwall-by-oasis-leads-the-uk-s-official-top-50-best-selling-britpop-songs__30860/';
const _rockColdplay = 'https://www.grammy.com/songs/yellow/';
const _rockNarda =
    'https://billboardphilippines.com/editorial-picks/curated/20-of-the-hottest-filipino-rock-songs-of-the-2000s-rivermaya-sandwich-sugarfree-typecast-rico-blanco/';
const _christmas =
    'https://www.officialcharts.com/chart-news/official-most-streamed-christmas-songs/';
const _christmasPh =
    'https://billboardphilippines.com/music/rediscover/jose-mari-chan-before-christmas/';

const discoveryCategories = <DiscoveryCategory>[
  DiscoveryCategory('Trending Now', 'Popular songs this season', null, []),
  DiscoveryCategory('OPM Favorites', 'Popular and familiar OPM picks', 'OPM', [
    DiscoveryPick(
      '2f4fa9e16bd6e61dd5b4d22f',
      DiscoveryTier.popular,
      _opmRock,
    ), // Ang Huling El Bimbo
    DiscoveryPick(
      '36e1cbb10e978f8014faa266',
      DiscoveryTier.curated,
      _opmKaraoke,
    ), // Basang-Basa Sa Ulan
    DiscoveryPick(
      '8d8ac5bc8145c60d756088ac',
      DiscoveryTier.curated,
      _catalog,
    ), // Bituing Walang Ningning
    DiscoveryPick(
      'ea21db35a9cd69ca49187392',
      DiscoveryTier.curated,
      _pilot,
    ), // Totoy Bibo
    DiscoveryPick(
      '04628af4a6da70079e87e24d',
      DiscoveryTier.curated,
      _catalog,
    ), // Araw Gabi
    DiscoveryPick(
      '9dfa63f3c7d7d4451afb82b5',
      DiscoveryTier.discovery,
      _catalog,
    ), // Bahay Kubo — Hale
    DiscoveryPick(
      '07d222621ac1b5f2250a82d2',
      DiscoveryTier.discovery,
      _catalog,
    ), // Awit Ng Kabataan
  ]),
  DiscoveryCategory(
    'International Hits',
    'Recognizable international songs',
    'International',
    [
      DiscoveryPick(
        '8b9d9e57583a758f582832dd',
        DiscoveryTier.popular,
        _intlEra,
      ), // Bohemian Rhapsody
      DiscoveryPick(
        '383c24c83f1ba7183f989391',
        DiscoveryTier.popular,
        _intlEra,
      ), // Billie Jean
      DiscoveryPick(
        '5d735984c9f8c439132ea419',
        DiscoveryTier.popular,
        _popGaga,
      ), // Bad Romance
      DiscoveryPick(
        'b0bb16093922f3a50e2b3b67',
        DiscoveryTier.curated,
        _catalog,
      ), // I Will Survive
      DiscoveryPick(
        'cd811e58165838c2b9f45ce2',
        DiscoveryTier.curated,
        _catalog,
      ), // Zombie
      DiscoveryPick(
        '0f861f8ca23c6041b2e940a6',
        DiscoveryTier.curated,
        _catalog,
      ), // My Way
      DiscoveryPick(
        '7f4dd6afa53d8e93fd0a5160',
        DiscoveryTier.discovery,
        _rockColdplay,
      ), // Yellow
      DiscoveryPick(
        '791a9f2fa0b297dd756ccec7',
        DiscoveryTier.discovery,
        _catalog,
      ), // Love Me Tender
    ],
  ),
  DiscoveryCategory('Love Songs', 'Romantic ballads and discoveries', null, [
    DiscoveryPick(
      '3688cbf659e3f4367be5deb6',
      DiscoveryTier.popular,
      _love,
    ), // Love Is All Around
    DiscoveryPick(
      '17f59c3a99c977b4fd90fc28',
      DiscoveryTier.popular,
      _love,
    ), // Everything I Do
    DiscoveryPick(
      '02cc1e55c4034fd12264134e',
      DiscoveryTier.popular,
      _love,
    ), // I Will Always Love You — Whitney
    DiscoveryPick(
      '56ebe232ef524dc049a6c873',
      DiscoveryTier.popular,
      _love,
    ), // My Heart Will Go On
    DiscoveryPick(
      '7874842dbad43f85aeca4775',
      DiscoveryTier.curated,
      _love,
    ), // I Don't Want To Miss A Thing
    DiscoveryPick(
      'a4866add2ac92b7c7a6f2587',
      DiscoveryTier.curated,
      _love,
    ), // Bleeding Love
    DiscoveryPick(
      'a00c460048a38edf667d0edb',
      DiscoveryTier.discovery,
      _catalog,
    ), // A Love Song
    DiscoveryPick(
      'faffb9c76e210bcc83e3590e',
      DiscoveryTier.discovery,
      _catalog,
    ), // A Very Special Love — Sarah
  ]),
  DiscoveryCategory('Duets', 'Songs recorded for two vocalists', null, [
    DiscoveryPick(
      'd439375a2d03f9ee0e7351fa',
      DiscoveryTier.popular,
      _duetSonny,
    ), // I Got You Babe
    DiscoveryPick(
      '6cf44ccb1de37a5545d6fe8d',
      DiscoveryTier.popular,
      _duetDisney,
    ), // Beauty And The Beast
    DiscoveryPick(
      '1208aa3e3992ce8953ef13a3',
      DiscoveryTier.popular,
      _duetEbony,
    ), // Ebony And Ivory
    DiscoveryPick(
      '7c882a717d8ef2abf45809bb',
      DiscoveryTier.popular,
      _duetBoy,
    ), // The Boy Is Mine
    DiscoveryPick(
      '68b7fb43a357ba7ca04a3a3e',
      DiscoveryTier.curated,
      _duetFound,
    ), // I Finally Found Someone
    DiscoveryPick(
      '14c3ddb1b3768b7314a9b54a',
      DiscoveryTier.discovery,
      _duetAfter,
    ), // After All
    DiscoveryPick(
      'fc4a81ff9a7d1ae3b43be2e7',
      DiscoveryTier.discovery,
      _duetEndless,
    ), // Endless Love; printed Roos & Ritchie
  ]),
  DiscoveryCategory(
    '80s & 90s Classics',
    'Verified original-release era',
    null,
    [
      DiscoveryPick(
        'b87501ad0b9815ce844164ea',
        DiscoveryTier.popular,
        _intlEra,
      ), // Take On Me, 1984
      DiscoveryPick(
        '383c24c83f1ba7183f989391',
        DiscoveryTier.popular,
        _intlEra,
      ), // Billie Jean, 1982
      DiscoveryPick(
        '0da37d54b51cc5c08610da65',
        DiscoveryTier.popular,
        _intlEra,
      ), // Wonderwall, 1995
      DiscoveryPick(
        'e6c237a2ffb34f1d2a52f611',
        DiscoveryTier.popular,
        _intlEra,
      ), // Smells Like Teen Spirit, 1991
      DiscoveryPick(
        '910f0323b00daee15bdbb96b',
        DiscoveryTier.popular,
        _intlEra,
      ), // Iris, 1998
      DiscoveryPick(
        '9e651aab95139b3b8c8828e6',
        DiscoveryTier.curated,
        _intlEra,
      ), // Don't Stop Believin', 1981
      DiscoveryPick(
        'b235b390f926e1ae6c03e48b',
        DiscoveryTier.curated,
        _intlEra,
      ), // Livin On A Prayer, 1986
      DiscoveryPick(
        '0206d5786fc8283e09567c6d',
        DiscoveryTier.discovery,
        _eraPrince,
      ), // 1999, 1982
    ],
  ),
  DiscoveryCategory('Pop & Rock', 'Genre-checked sing-alongs', null, [
    DiscoveryPick(
      '5d735984c9f8c439132ea419',
      DiscoveryTier.popular,
      _popGaga,
    ), // Bad Romance, pop
    DiscoveryPick(
      'e6c237a2ffb34f1d2a52f611',
      DiscoveryTier.popular,
      _rockNirvana,
    ), // Smells Like Teen Spirit, rock
    DiscoveryPick(
      '0da37d54b51cc5c08610da65',
      DiscoveryTier.popular,
      _rockOasis,
    ), // Wonderwall, Britpop
    DiscoveryPick(
      '7f4dd6afa53d8e93fd0a5160',
      DiscoveryTier.curated,
      _rockColdplay,
    ), // Yellow, rock
    DiscoveryPick(
      '2f4fa9e16bd6e61dd5b4d22f',
      DiscoveryTier.curated,
      _opmRock,
    ), // Ang Huling El Bimbo, rock
    DiscoveryPick(
      '8b9d9e57583a758f582832dd',
      DiscoveryTier.curated,
      _catalog,
    ), // Bohemian Rhapsody, rock
    DiscoveryPick(
      '06e68bda6c39029227d1320a',
      DiscoveryTier.discovery,
      _rockNarda,
    ), // Narda, Pinoy rock
    DiscoveryPick(
      'c5b0c8a58acf0ed20a603c4e',
      DiscoveryTier.discovery,
      _catalog,
    ), // Jailhouse Rock
  ]),
  DiscoveryCategory(
    'Christmas Favorites',
    'Holiday standards and Filipino favorites',
    null,
    [
      DiscoveryPick(
        '037229126e4cee543044d1e6',
        DiscoveryTier.popular,
        _christmas,
      ), // Last Christmas
      DiscoveryPick(
        '51995bf51f3e3960daa5e72d',
        DiscoveryTier.popular,
        _christmas,
      ), // White Christmas
      DiscoveryPick(
        '2fd2b78d3db07407e159a3f5',
        DiscoveryTier.curated,
        _christmas,
      ), // Christmas Song, Nat King Cole
      DiscoveryPick(
        '43314f313a588f0d36e27654',
        DiscoveryTier.curated,
        _christmasPh,
      ), // Christmas In Our Hearts
      DiscoveryPick(
        '1ef0e8b1fe1fdc7f418ec145',
        DiscoveryTier.curated,
        _catalog,
      ), // Jingle Bells
      DiscoveryPick(
        '6825c687e9bf40b219805fd1',
        DiscoveryTier.curated,
        _catalog,
      ), // Silent Night
      DiscoveryPick(
        'e8d58546fbf15cd5ae4582bd',
        DiscoveryTier.discovery,
        _christmasPh,
      ), // A Perfect Christmas
      DiscoveryPick(
        'a6d00b12de6e7f1cbdf9be84',
        DiscoveryTier.discovery,
        _catalog,
      ), // Feliz Navidad
    ],
  ),
];
