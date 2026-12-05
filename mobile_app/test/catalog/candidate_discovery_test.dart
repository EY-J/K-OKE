import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/catalog/candidate_discovery.dart';
import 'package:koke_mobile/catalog/catalog_database.dart';
import 'package:koke_mobile/catalog/catalog_repository.dart';
import 'package:koke_mobile/catalog/migration_001.dart';
import 'package:koke_mobile/catalog/karaoke_query_expansion.dart';
import 'package:koke_mobile/songbook/youtube_result.dart';
import 'package:koke_mobile/songbook/youtube_search_api.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _haranaId = 'zF0fItihuAo';

Map<String, dynamic> _item(
  String id, {
  String title = 'Totoy Bibo (Karaoke) Vhong Navarro',
  bool embeddable = true,
  String privacy = 'public',
  bool blockedInPh = false,
}) => {
  'id': id,
  'snippet': {
    'title': title,
    'description': 'Fixture karaoke description',
    'channelTitle': 'Harana Karaoke',
  },
  'status': {'privacyStatus': privacy, 'embeddable': embeddable},
  'contentDetails': {
    if (blockedInPh)
      'regionRestriction': {
        'blocked': ['PH'],
      },
  },
};

class _FixtureSearch extends YouTubeSearchApi {
  _FixtureSearch() : super(apiKey: 'fixture-only');
  final queries = <String>[];

  @override
  Future<List<YouTubeResult>> search(String query) async {
    queries.add(query);
    return const [
      YouTubeResult(
        videoId: _haranaId,
        title: 'Totoy Bibo Karaoke',
        description: '',
        channelTitle: 'Harana Karaoke',
      ),
    ];
  }
}

void main() {
  sqfliteFfiInit();

  test('ordinary title expands, qualified terms are not repeated', () {
    expect(karaokeDiscoveryQueries(' Zombie '), [
      'Zombie Karaoke',
      'Zombie Instrumental Karaoke',
      'Zombie Minus One',
      'Zombie Sing Along',
    ]);
    for (final title in [
      'My Way',
      'Perfect',
      'Totoy Bibo',
      'Bohemian Rhapsody',
    ]) {
      expect(karaokeDiscoveryQueries(title).first, '$title Karaoke');
    }
    expect(karaokeDiscoveryQueries('Zombie Karaoke'), ['Zombie Karaoke']);
    expect(karaokeDiscoveryQueries('My Way Minus One'), ['My Way Minus One']);
    expect(karaokeDiscoveryQueries('Perfect sing along'), [
      'Perfect sing along Karaoke',
    ]);
    expect(karaokeDiscoveryQueries('Zombie Instrumental'), [
      'Zombie Instrumental Karaoke',
    ]);
    expect(karaokeDiscoveryQueries('  '), isEmpty);
  });

  Future<Database> emptyReviewDatabase() => databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 1,
      onConfigure: (database) async =>
          database.execute('PRAGMA foreign_keys = ON'),
      onCreate: (database, version) => migrateCatalogToV1(database),
    ),
  );

  test('details parser keeps public embeddable possible karaoke private', () {
    final body = jsonEncode({
      'items': [
        _item(_haranaId),
        _item(_haranaId),
        _item('abcdefghijk', title: 'Official Music Video'),
        _item('mnopqrstuvw', privacy: 'private'),
        _item('12345678901', embeddable: false),
        _item('zyxwvutsrqp', blockedInPh: true),
      ],
    });
    final found = parsePilotVideoDetails(body, [
      _haranaId,
      'abcdefghijk',
      'mnopqrstuvw',
      '12345678901',
      'zyxwvutsrqp',
    ], DateTime.utc(2026, 11, 18));
    expect(found.map((candidate) => candidate.videoId), [_haranaId]);
    expect(found.single.originalTitle, 'Totoy Bibo (Karaoke) Vhong Navarro');
    expect(isPotentialKaraokeMetadata('Official Audio', 'karaoke'), isFalse);
    expect(
      isPotentialKaraokeMetadata('Official Music Video Karaoke', ''),
      isFalse,
    );
    expect(isPotentialKaraokeMetadata('Live Performance Karaoke', ''), isFalse);
    expect(isPotentialKaraokeMetadata('Reaction Karaoke', ''), isFalse);
    expect(
      isPotentialKaraokeMetadata('Zombie Vocal Cover Karaoke', ''),
      isFalse,
    );
    expect(isPotentialKaraokeMetadata('Zombie', 'karaoke playlist'), isFalse);
    expect(isPotentialKaraokeMetadata('Zombie Minus One', ''), isTrue);
  });

  test(
    'Data API details use Android identity and save only private candidate',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      String? packageHeader;
      String? certHeader;
      String? requestedId;
      var detailsRequests = 0;
      server.listen((request) async {
        detailsRequests++;
        packageHeader = request.headers.value('X-Android-Package');
        certHeader = request.headers.value('X-Android-Cert');
        requestedId = request.uri.queryParameters['id'];
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'items': [_item(_haranaId)],
          }),
        );
        await request.response.close();
      });
      final db = await emptyReviewDatabase();
      addTearDown(db.close);
      final catalog = CatalogRepository(db);
      final search = _FixtureSearch();
      final discovery = CandidateDiscovery(
        searchApi: search,
        catalog: catalog,
        androidIdentity: () async => const AndroidApiIdentity(
          'com.koke.mobile',
          '00112233445566778899AABBCCDDEEFF00112233',
        ),
        detailsEndpoint: Uri.parse(
          'http://127.0.0.1:${server.port}/youtube/v3/videos',
        ),
      );
      final found = await discovery.searchPilot('Totoy Bibo Vhong Navarro');
      expect(search.queries, [
        'Totoy Bibo Vhong Navarro Karaoke',
        'Totoy Bibo Vhong Navarro Instrumental Karaoke',
        'Totoy Bibo Vhong Navarro Minus One',
        'Totoy Bibo Vhong Navarro Sing Along',
      ]);
      expect(found.single.videoId, _haranaId);
      expect(packageHeader, 'com.koke.mobile');
      expect(certHeader, '00112233445566778899AABBCCDDEEFF00112233');
      expect(requestedId, _haranaId);
      expect(detailsRequests, 1);
      expect(await db.query('discovery_candidate'), hasLength(1));
      expect(await catalog.searchApproved('Totoy Bibo'), isEmpty);
      expect(await db.query('song'), isEmpty);
      expect(await db.query('verification_event'), isEmpty);
    },
  );

  test(
    'observed metadata fallback stays private and creates no approval',
    () async {
      final db = await emptyReviewDatabase();
      addTearDown(db.close);
      final catalog = CatalogRepository(db);
      final discovery = CandidateDiscovery(
        searchApi: _FixtureSearch(),
        catalog: catalog,
      );
      final candidate = await discovery.recordObservedCandidate(
        videoId: 'ki6GPleDNPg',
        title: 'TOTOY BIBO - Vhong Navarro (Karaoke Version)',
        channel: 'Global KaraokeyTV',
      );
      expect(candidate.videoId, 'ki6GPleDNPg');
      expect(await db.query('discovery_candidate'), hasLength(1));
      expect(await db.query('verification_event'), isEmpty);
      expect(await db.query('song'), isEmpty);
      expect(await catalog.searchApproved('Totoy Bibo'), isEmpty);
    },
  );

  test('manual fallback cannot rewrite an approved pilot record', () async {
    final db = await openCatalogDatabase(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    addTearDown(db.close);
    final discovery = CandidateDiscovery(
      searchApi: _FixtureSearch(),
      catalog: CatalogRepository(db),
    );
    await expectLater(
      discovery.recordObservedCandidate(
        videoId: 'ki6GPleDNPg',
        title: 'Changed title',
        channel: 'Changed channel',
      ),
      throwsStateError,
    );
    expect(
      (await db.query(
        'karaoke_video',
        where: 'video_id = ?',
        whereArgs: ['ki6GPleDNPg'],
      )).single['available'],
      0,
    );
  });

  test(
    'unavailable pilot upload is excluded from automatic public results',
    () async {
      final db = await openCatalogDatabase(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      addTearDown(db.close);
      final excluded = await CatalogRepository(db)
          .excludedAutomaticVideoIds(['ki6GPleDNPg', _haranaId]);
      expect(excluded, {'ki6GPleDNPg'});
    },
  );
}
