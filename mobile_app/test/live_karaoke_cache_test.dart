import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/songbook/live_karaoke_search.dart';
import 'package:koke_mobile/songbook/youtube_result.dart';
import 'package:koke_mobile/songbook/youtube_search_api.dart';

class _SearchApi extends YouTubeSearchApi {
  _SearchApi(this.titles) : super(apiKey: 'fixture-only');

  final Map<String, String> titles;
  final Map<String, String> _ids = {};
  int calls = 0;
  bool failNext = false;
  YouTubeSearchFailure failKind = YouTubeSearchFailure.network;

  @override
  Future<List<YouTubeResult>> search(String query) async {
    calls++;
    if (failNext) {
      failNext = false;
      throw YouTubeSearchException(
        failKind,
        'Fixture search failure',
      );
    }
    final name = query.trim().split(RegExp(r'\s+')).first.toLowerCase();
    if (!titles.containsKey(name)) return const [];
    final id = _ids.putIfAbsent(
      name,
      () => (titles.keys.toList().indexOf(name) + 1).toString().padLeft(11, '0'),
    );
    return [
      YouTubeResult(
        videoId: id,
        title: '${titles[name]} Karaoke',
        description: '',
        channelTitle: 'Fixture Karaoke Channel',
      ),
    ];
  }

  String? titleForId(String id) {
    for (final entry in _ids.entries) {
      if (entry.value == id) return titles[entry.key];
    }
    return null;
  }
}

class _DetailsFixture {
  _DetailsFixture(this.server, this.api) {
    server.listen((request) async {
      calls++;
      if (failNext) {
        failNext = false;
        request.response.statusCode = 403;
        request.response.write('{"error":{"message":"fixture denied"}}');
      } else {
        final ids = (request.uri.queryParameters['id'] ?? '').split(',');
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'items': [
              for (final id in ids)
                if (api.titleForId(id) case final title?)
                  {
                    'id': id,
                    'snippet': {
                      'title': '$title Karaoke',
                      'description': '',
                      'channelTitle': 'Fixture Karaoke Channel',
                    },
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

  final HttpServer server;
  final _SearchApi api;
  int calls = 0;
  bool failNext = false;

  LiveKaraokeSearch live({
    DateTime Function()? clock,
    int cacheCapacity = 50,
  }) => LiveKaraokeSearch(
    searchApi: api,
    androidIdentity: () async => const AndroidApiIdentity(
      'com.koke.mobile',
      '00112233445566778899AABBCCDDEEFF00112233',
    ),
    detailsEndpoint: Uri.parse(
      'http://127.0.0.1:${server.port}/youtube/v3/videos',
    ),
    clock: clock,
    cacheCapacity: cacheCapacity,
  );
}

Future<_DetailsFixture> _fixture() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  return _DetailsFixture(
    server,
    _SearchApi({
      'zombie': 'Zombie',
      'perfect': 'Perfect',
      'narda': 'Narda',
    }),
  );
}

void main() {
  test('hit keeps retrieval timestamp and copies; expiry uses insertion', () async {
    final http = await _fixture();
    var now = DateTime.utc(2026, 12, 14);
    final live = http.live(clock: () => now);
    final first = await live.search('Zombie');
    expect(first, hasLength(1));
    expect((http.api.calls, http.calls), (2, 1));
    now = now.add(const Duration(minutes: 14));
    final cached = await live.search(' zOmBiE ');
    expect(cached.single.checkedAt, first.single.checkedAt);
    cached.clear();
    expect(await live.search('Zombie'), hasLength(1));
    expect((http.api.calls, http.calls), (2, 1));
    now = now.add(const Duration(minutes: 1));
    final refreshed = await live.search('Zombie');
    expect(refreshed.single.checkedAt, now);
    expect((http.api.calls, http.calls), (4, 2));
  });

  test('capacity is bounded and the least recently used entry is evicted', () async {
    final http = await _fixture();
    final live = http.live(cacheCapacity: 2);
    expect(http.live().cacheCapacity, 50);
    expect(await live.search('Zombie'), hasLength(1));
    expect(await live.search('Perfect'), hasLength(1));
    expect(await live.search('Zombie'), hasLength(1));
    expect(await live.search('Narda'), hasLength(1));
    expect(await live.search('Zombie'), hasLength(1));
    expect((http.api.calls, http.calls), (6, 3));
    expect(await live.search('Perfect'), hasLength(1));
    expect((http.api.calls, http.calls), (8, 4));
  });

  test('search and details errors are never cached', () async {
    final http = await _fixture();
    final live = http.live();
    http.api.failNext = true;
    await expectLater(live.search('Zombie'), throwsA(isA<YouTubeSearchException>()));
    expect(await live.search('Zombie'), hasLength(1));
    expect((http.api.calls, http.calls), (3, 1));

    http.failNext = true;
    await expectLater(live.search('Perfect'), throwsA(isA<YouTubeSearchException>()));
    expect(await live.search('Perfect'), hasLength(1));
    expect((http.api.calls, http.calls), (7, 3));
  });

  test('daily quota failure stops further manual query variants', () async {
    final http = await _fixture();
    final live = http.live();
    http.api.failNext = true;
    http.api.failKind = YouTubeSearchFailure.dailyQuotaExceeded;
    await expectLater(live.search('Zombie'),
        throwsA(isA<YouTubeSearchException>().having(
          (error) => error.kind, 'kind',
          YouTubeSearchFailure.dailyQuotaExceeded,
        )));
    expect(http.api.calls, 1);
    expect(http.calls, 0);
  });

  test('concurrent failure reaches all waiters and does not block retry', () async {
    final http = await _fixture();
    final live = http.live();
    http.api.failNext = true;
    final errors = await Future.wait([
      for (var index = 0; index < 3; index++)
        live.search('Zombie').then<Object>(
          (_) => 'unexpected success',
          onError: (Object error) => error,
        ),
    ]);
    expect(errors.every((error) => error is YouTubeSearchException), isTrue);
    expect((http.api.calls, http.calls), (1, 0));
    expect(await live.search('Zombie'), hasLength(1));
    expect((http.api.calls, http.calls), (3, 1));
  });

  test('pending capacity waits and still coalesces an overflow query', () async {
    final http = await _fixture();
    final live = http.live(cacheCapacity: 2);
    final results = await Future.wait([
      live.search('Zombie'),
      live.search('Perfect'),
      live.search('Narda'),
      live.search('Narda'),
    ]);
    expect(results.every((items) => items.length == 1), isTrue);
    expect((http.api.calls, http.calls), (6, 3));
  });

  test('empty results are not retained and service instances stay isolated', () async {
    final http = await _fixture();
    final first = http.live();
    expect(await first.search('Unknown'), isEmpty);
    expect(await first.search('Unknown'), isEmpty);
    expect((http.api.calls, http.calls), (8, 0));
    expect(await first.search('Zombie'), hasLength(1));
    expect(await http.live().search('Zombie'), hasLength(1));
    expect((http.api.calls, http.calls), (12, 2));
  });
}
