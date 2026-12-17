import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/songbook/live_karaoke_search.dart';
import 'package:koke_mobile/songbook/youtube_search_api.dart';

/// Exercises the real Phone search and details HTTP paths with no external API.
class _SearchFixture {
  _SearchFixture(this.server) {
    server.listen((request) async {
      final isSearch = request.uri.path.endsWith('/search');
      if (isSearch) {
        searchRequests++;
      } else {
        detailRequests++;
      }
      if (isSearch && failNextSearch) {
        failNextSearch = false;
        request.response.statusCode = 403;
        request.response.write('{"error":{"message":"fixture denied"}}');
      } else if (!isSearch && failNextDetails) {
        failNextDetails = false;
        request.response.statusCode = 403;
        request.response.write('{"error":{"message":"fixture denied"}}');
      } else {
        final q = request.uri.queryParameters['q'] ?? '';
        final name = names.firstWhere(
          (name) => q.toLowerCase().startsWith(name.toLowerCase()),
          orElse: () => '',
        );
        final ids = isSearch
            ? (name.isEmpty ? <String>[] : idsFor(name))
            : (request.uri.queryParameters['id'] ?? '').split(',');
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'items': [
              for (final id in ids)
                if (isSearch)
                  {
                    'id': {'videoId': id},
                    'snippet': snippetFor(id),
                  }
                else
                  {
                    'id': id,
                    'snippet': snippetFor(id),
                    'status': {'privacyStatus': 'public', 'embeddable': true},
                    'contentDetails': <String, Object>{},
                  },
            ],
          }),
        );
      }
      await request.response.close();
    });
  }

  static const names = ['Bad Romance', 'Zombie', 'Perfect', 'Last Christmas'];
  final HttpServer server;
  int searchRequests = 0;
  int detailRequests = 0;
  bool failNextSearch = false;
  bool failNextDetails = false;

  List<String> idsFor(String name) {
    final index = names.indexOf(name) + 1;
    return [for (var i = 1; i <= 3; i++) '$index$i'.padLeft(11, '0')];
  }

  Map<String, String> snippetFor(String id) {
    final index = int.parse(id.substring(9, 10)) - 1;
    return {
      'title': '${names[index]} Karaoke',
      'description': '',
      'channelTitle': 'Karaoke Studio',
    };
  }

  LiveKaraokeSearch live({
    DateTime Function()? clock,
    int cacheCapacity = 50,
  }) {
    Future<AndroidApiIdentity> identity() async => const AndroidApiIdentity(
      'com.koke.mobile',
      '00112233445566778899AABBCCDDEEFF00112233',
    );
    return LiveKaraokeSearch(
      searchApi: YouTubeSearchApi(
        apiKey: 'local-fixture-only',
        androidIdentity: identity,
        endpoint: Uri.parse('http://127.0.0.1:${server.port}/youtube/v3/search'),
      ),
      androidIdentity: identity,
      detailsEndpoint: Uri.parse(
        'http://127.0.0.1:${server.port}/youtube/v3/videos',
      ),
      clock: clock,
      cacheCapacity: cacheCapacity,
    );
  }
}

Future<_SearchFixture> _fixture() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  return _SearchFixture(server);
}

void main() {
  test('baseline versus cached HTTP counts for identical scenarios', () async {
    final http = await _fixture();
    Future<void> runScenarios(LiveKaraokeSearch Function() service) async {
      expect(await service().search('Bad Romance'), hasLength(3));
      expect(await service().search('Bad Romance'), hasLength(3));
      expect(await service().search('bAd rOmAnCe'), hasLength(3));
      expect(await service().search('  bad   ROMANCE  '), hasLength(3));
      final concurrent = await Future.wait([
        service().search('Zombie'),
        service().search('Zombie'),
        service().search('Zombie'),
      ]);
      expect(concurrent.every((items) => items.length == 3), isTrue);
      final different = await Future.wait([
        service().search('Perfect'),
        service().search('Last Christmas'),
      ]);
      expect(different.every((items) => items.length == 3), isTrue);
    }

    // A fresh service per call reproduces the prior no-reuse behavior.
    await runScenarios(http.live);
    expect((http.searchRequests, http.detailRequests), (9, 9));
    http.searchRequests = 0;
    http.detailRequests = 0;

    final shared = http.live();
    await runScenarios(() => shared);
    expect((http.searchRequests, http.detailRequests), (4, 4));
    // Five search.list and five Phone videos.list requests were avoided.
  });

  test('cache hit preserves retrieval time; TTL refreshes from insertion', () async {
    final http = await _fixture();
    var now = DateTime.utc(2026, 12, 14, 0);
    final live = http.live(clock: () => now);
    final first = await live.search('Zombie');
    expect((http.searchRequests, http.detailRequests), (1, 1));
    now = now.add(const Duration(minutes: 14));
    final cached = await live.search(' ZOMBIE ');
    expect(cached.map((result) => result.checkedAt),
        first.map((result) => result.checkedAt));
    expect((http.searchRequests, http.detailRequests), (1, 1));
    cached.clear();
    expect(await live.search('Zombie'), hasLength(3));
    now = now.add(const Duration(minutes: 1));
    final refreshed = await live.search('Zombie');
    expect(refreshed, hasLength(3));
    expect(refreshed.map((result) => result.checkedAt), everyElement(now));
    expect((http.searchRequests, http.detailRequests), (2, 2));
  });

  test('bounded LRU evicts the least recently used result', () async {
    final http = await _fixture();
    final live = http.live(cacheCapacity: 2);
    expect(live.cacheCapacity, 2);
    expect(await live.search('Zombie'), hasLength(3));
    expect(await live.search('Perfect'), hasLength(3));
    expect(await live.search('Zombie'), hasLength(3)); // Touch oldest.
    expect(await live.search('Last Christmas'), hasLength(3));
    expect(await live.search('Zombie'), hasLength(3)); // Still cached.
    expect((http.searchRequests, http.detailRequests), (3, 3));
    expect(await live.search('Perfect'), hasLength(3)); // Evicted.
    expect((http.searchRequests, http.detailRequests), (4, 4));
    expect(http.live().cacheCapacity, 50);
  });

  test('search and detail failures are not cached; later retry works', () async {
    final http = await _fixture();
    final live = http.live();
    http.failNextSearch = true;
    await expectLater(live.search('Zombie'), throwsA(isA<YouTubeSearchException>()));
    expect(await live.search('Zombie'), hasLength(3));
    expect((http.searchRequests, http.detailRequests), (2, 1));

    http.failNextDetails = true;
    await expectLater(live.search('Perfect'), throwsA(isA<YouTubeSearchException>()));
    expect(await live.search('Perfect'), hasLength(3));
    expect((http.searchRequests, http.detailRequests), (4, 3));
  });

  test('concurrent failure reaches every caller and permits a retry', () async {
    final http = await _fixture();
    final live = http.live();
    http.failNextSearch = true;
    final results = await Future.wait([
      for (var i = 0; i < 3; i++)
        live.search('Zombie').then<Object>(
          (_) => 'unexpected success',
          onError: (Object error) => error,
        ),
    ]);
    expect(results.every((result) => result is YouTubeSearchException), isTrue);
    expect((http.searchRequests, http.detailRequests), (1, 0));
    expect(await live.search('Zombie'), hasLength(3));
    expect((http.searchRequests, http.detailRequests), (2, 1));
  });

  test('empty searches are not cached', () async {
    final http = await _fixture();
    final live = http.live();
    expect(await live.search('Unknown Song'), isEmpty);
    expect(await live.search('Unknown Song'), isEmpty);
    expect((http.searchRequests, http.detailRequests), (8, 0));
  });
}
