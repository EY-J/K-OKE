import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/queue_wait_estimate.dart';
import 'package:koke_mobile/songbook/discovery_classifications.dart';
import 'package:koke_mobile/songbook/dynamic_discovery.dart';
import 'package:koke_mobile/songbook/live_karaoke_search.dart';
import 'package:koke_mobile/songbook/trending_songs.dart';
import 'package:koke_mobile/songbook/youtube_api_usage.dart';
import 'package:koke_mobile/songbook/youtube_search_api.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _identity = AndroidApiIdentity(
  'com.koke.mobile', '00112233445566778899AABBCCDDEEFF00112233',
);

String _id(int track, int variant) =>
    'T${track.toString().padLeft(2, '0')}$variant'.padRight(11, '0');

class _Calls {
  int search = 0;
  int details = 0;
  int queue = 0;
  int chart = 0;

  int get total => search + details + queue + chart;
}

void main() {
  sqfliteFfiInit();
  setUp(() => YouTubeApiUsage.instance.resetForTest());

  test('casual, regular, heavy and repeat extremes use actual local HTTP', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var calls = _Calls();
    server.listen((request) async {
      final part = request.uri.queryParameters['part'];
      final isSearch = request.uri.path.endsWith('/search');
      final isQueue = part == 'contentDetails';
      if (isSearch) {
        calls.search++;
      } else if (isQueue) {
        calls.queue++;
      } else {
        calls.details++;
      }
      final track = isSearch
          ? int.parse(RegExp(r'\d+').firstMatch(
              request.uri.queryParameters['q']!)!.group(0)!)
          : 0;
      final ids = isSearch
          ? [for (var i = 1; i <= 3; i++) _id(track, i)]
          : (request.uri.queryParameters['id'] ?? '').split(',');
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({
        'items': [
          for (final id in ids)
            if (isSearch)
              {
                'id': {'videoId': id},
                'snippet': {
                  'title': 'Track ${id.substring(1, 3)} Karaoke',
                  'description': '',
                  'channelTitle': 'Fixture Karaoke',
                },
              }
            else
              {
                'id': id,
                'snippet': {
                  'title': 'Track ${id.substring(1, 3)} Karaoke',
                  'description': '',
                  'channelTitle': 'Fixture Karaoke',
                },
                'status': {'privacyStatus': 'public', 'embeddable': true},
                'contentDetails': {'duration': 'PT3M'},
              },
        ],
      }));
      await request.response.close();
    });
    final searchUri = Uri.parse(
        'http://127.0.0.1:${server.port}/youtube/v3/search');
    final videosUri = Uri.parse(
        'http://127.0.0.1:${server.port}/youtube/v3/videos');
    Future<AndroidApiIdentity> identity() async => _identity;
    LiveKaraokeSearch service(QueueDurationCache? durationCache) =>
        LiveKaraokeSearch(
          searchApi: YouTubeSearchApi(
            apiKey: 'fixture-only', androidIdentity: identity,
            endpoint: searchUri,
          ),
          androidIdentity: identity,
          detailsEndpoint: videosUri,
          durationCache: durationCache,
        );
    final rawQueue = YouTubeQueueDurationLookup(
      apiKey: 'fixture-only', androidIdentity: identity,
      endpoint: videosUri,
    ).call;

    Future<_Calls> scenario(List<int> tracks, {required bool optimized}) async {
      calls = _Calls();
      YouTubeApiUsage.instance.resetForTest();
      final durationCache = optimized ? QueueDurationCache(lookup: rawQueue) : null;
      final shared = optimized ? service(durationCache) : null;
      for (final track in tracks) {
        // The first selection represents an offline Songbook entry entering
        // the same karaoke search. Remaining entries use the Home search.
        final result = await (shared ?? service(null)).search(
            'Track ${track.toString().padLeft(2, '0')}');
        expect(result, hasLength(3));
      }
      for (var opening = 0; opening < 5; opening++) {
        final result = optimized
            ? await durationCache!.lookup([_id(tracks.first, 1)])
            : await rawQueue([_id(tracks.first, 1)]);
        expect(result[_id(tracks.first, 1)], 180000);
      }
      final measured = calls;
      expect(YouTubeApiUsage.instance.snapshot['search.attempts'],
          measured.search);
      expect(YouTubeApiUsage.instance.snapshot['videos.attempts'],
          measured.details + measured.queue);
      return measured;
    }

    for (final (name, tracks, unique) in [
      ('casual', [1, 2], 2),
      ('regular-moderate', [1, 2, 3, 1, 2], 3),
      ('heavy-unique', [for (var i = 1; i <= 15; i++) i], 15),
      ('heavy-moderate', [for (var i = 0; i < 15; i++) i % 10 + 1], 10),
      ('heavy-repeated', [for (var i = 0; i < 15; i++) i % 3 + 1], 3),
    ]) {
      final original = await scenario(tracks, optimized: false);
      final current = await scenario(tracks, optimized: true);
      expect((original.search, original.details, original.queue),
          (tracks.length, tracks.length, 5));
      expect((current.search, current.details, current.queue),
          (unique, unique, 0));
      debugPrint('KOKE_COMBINED_PROFILE $name actions=${tracks.length} '
          'unique=$unique original=${original.search}/${original.details}/${original.queue} '
          'current=${current.search}/${current.details}/${current.queue} '
          'avoided=${original.total - current.total}');
    }
  });

  test('cold and warm Discover and Trending use one real fixture route', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final calls = _Calls();
    const id = 'F0000000001';
    server.listen((request) async {
      final isSearch = request.uri.path.endsWith('/search');
      if (isSearch) {
        calls.search++;
      } else if (request.uri.queryParameters.containsKey('chart')) {
        calls.chart++;
      } else {
        calls.details++;
      }
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({
        'items': [
          if (isSearch)
            {'id': {'videoId': id}}
          else
            {
              'id': id,
              'snippet': {
                'title': 'Mariah Deborah - Na Para Bang (Official Music Video)',
                'channelTitle': 'Mariah Deborah',
                'categoryId': '10',
                'liveBroadcastContent': 'none',
              },
            },
        ],
      }));
      await request.response.close();
    });
    Future<Map<String, dynamic>> fetch(Uri uri, AndroidApiIdentity _) async {
      final client = HttpClient();
      try {
        final target = Uri.parse(
            'http://127.0.0.1:${server.port}${uri.path}?${uri.query}');
        final response = await (await client.getUrl(target)).close();
        return jsonDecode(await utf8.decoder.bind(response).join())
            as Map<String, dynamic>;
      } finally {
        client.close(force: true);
      }
    }
    final now = DateTime.now().toUtc();
    final dir = await Directory.systemTemp.createTemp('koke-combined-benchmark-');
    addTearDown(() => dir.delete(recursive: true));
    final discoveryStore = await DynamicDiscoveryStore.open(
      factory: databaseFactoryFfi,
      path: '${dir.path}${Platform.pathSeparator}discovery.db',
    );
    final trendingStore = await TrendingSongsStore.open(
      factory: databaseFactoryFfi,
      path: '${dir.path}${Platform.pathSeparator}trending.db',
    );
    final discovery = DynamicDiscoveryRepository(
      discoveryStore, apiKey: 'fixture-only',
      androidIdentity: () async => _identity, fetch: fetch, clock: () => now,
    );
    final trending = TrendingSongsRepository(
      trendingStore, apiKey: 'fixture-only',
      androidIdentity: () async => _identity, fetch: fetch, clock: () => now,
    );
    addTearDown(() async {
      await discovery.close();
      await trending.close();
    });
    expect((await discovery.load(discoveryCategories[1])).songs, hasLength(1));
    expect((await trending.load()).songs, hasLength(1));
    expect((calls.search, calls.details, calls.chart), (1, 1, 1));
    expect((await discovery.load(discoveryCategories[1])).songs, hasLength(1));
    expect((await trending.load()).songs, hasLength(1));
    expect((calls.search, calls.details, calls.chart), (1, 1, 1));
    debugPrint('KOKE_COMBINED_DISCOVER cold=1search+1video+1trendingVideo '
        'warm=0additionalHTTP');
  });
}
