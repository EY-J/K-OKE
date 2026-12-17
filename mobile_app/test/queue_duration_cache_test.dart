import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/queue_wait_estimate.dart';
import 'package:koke_mobile/songbook/youtube_search_api.dart';
import 'package:koke_mobile/songbook/youtube_api_usage.dart';

const _a = 'aS2mCY0o12k';
const _b = 'gKQSNuRQZJ0';
const _c = 'ki6GPleDNPg';

class _Fixture {
  _Fixture(this.server) {
    server.listen((request) async {
      requests++;
      batches.add((request.uri.queryParameters['id'] ?? '').split(','));
      if (failNext) {
        failNext = false;
        request.response.statusCode = 503;
      } else {
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'items': [
              for (final id in batches.last)
                if (durations[id] case final duration?)
                  {
                    'id': id,
                    'contentDetails': {'duration': duration},
                  },
            ],
          }),
        );
      }
      await request.response.close();
    });
  }

  final HttpServer server;
  final durations = <String, String>{_a: 'PT4M', _b: 'PT3M', _c: 'PT5M'};
  final batches = <List<String>>[];
  int requests = 0;
  bool failNext = false;

  QueueDurationLookup get raw => YouTubeQueueDurationLookup(
    apiKey: 'fixture-only',
    androidIdentity: () async => const AndroidApiIdentity(
      'com.koke.mobile',
      '00112233445566778899AABBCCDDEEFF00112233',
    ),
    endpoint: Uri.parse('http://127.0.0.1:${server.port}/youtube/v3/videos'),
  ).call;
}

Future<_Fixture> _fixture() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  return _Fixture(server);
}

void main() {
  setUp(() => YouTubeApiUsage.instance.resetForTest());
  test(
    'first, repeated, and five Queue openings reuse one HTTP request',
    () async {
      final http = await _fixture();
      for (var i = 0; i < 5; i++) {
        expect(await http.raw([_a, _b]), {_a: 240000, _b: 180000});
      }
      expect(http.requests, 5); // Previous widget-local behavior.
      http.requests = 0;
      final cache = QueueDurationCache(lookup: http.raw);
      for (var i = 0; i < 5; i++) {
        expect(await cache.lookup([_a, _b]), {_a: 240000, _b: 180000});
      }
      expect(http.requests, 1); // Four videos.list calls avoided.
      expect(YouTubeApiUsage.instance.snapshot['queueDuration.attempts'], 6);
      expect(YouTubeApiUsage.instance.snapshot['videos.attempts'], 6);
      expect(YouTubeApiUsage.instance.snapshot['queueDuration.cacheHits'], 8);
    },
  );

  test(
    'partial cache and duplicate IDs request only unique missing IDs',
    () async {
      final http = await _fixture();
      final cache = QueueDurationCache(lookup: http.raw);
      expect(await cache.lookup([_a, _a]), {_a: 240000});
      expect(http.batches.last, [_a]);
      expect(await cache.lookup([_a, _b, _b]), {_a: 240000, _b: 180000});
      expect(http.batches.last, [_b]);
      expect(http.requests, 2);
    },
  );

  test('overlapping refreshes share the same pending video request', () async {
    final http = await _fixture();
    final cache = QueueDurationCache(lookup: http.raw);
    final results = await Future.wait([
      cache.lookup([_a, _b]),
      cache.lookup([_b, _c]),
      cache.lookup([_a, _c]),
    ]);
    expect(results[0], {_a: 240000, _b: 180000});
    expect(results[1], {_b: 180000, _c: 300000});
    expect(results[2], {_a: 240000, _c: 300000});
    expect(http.requests, 2);
    expect(http.batches, [
      [_a, _b],
      [_c],
    ]);
  });

  test('three identical concurrent openings use one HTTP batch', () async {
    final http = await _fixture();
    await Future.wait([
      for (var i = 0; i < 3; i++) http.raw([_a, _b]),
    ]);
    expect(http.requests, 3); // Prior independent lookups.
    http.requests = 0;
    final cache = QueueDurationCache(lookup: http.raw);
    final results = await Future.wait([
      for (var i = 0; i < 3; i++) cache.lookup([_a, _b]),
    ]);
    expect(results.every((result) => result[_a] == 240000), isTrue);
    expect(http.requests, 1); // Two calls avoided.
  });

  test('missing IDs remain in batches of at most fifty', () async {
    final batches = <List<String>>[];
    final cache = QueueDurationCache(
      lookup: (ids) async {
        batches.add(ids);
        return {for (final id in ids) id: 180000};
      },
    );
    final ids = [for (var i = 0; i < 51; i++) i.toString().padLeft(11, '0')];
    expect((await cache.lookup(ids)).length, 51);
    expect(batches.map((batch) => batch.length), [50, 1]);
  });

  test('expiry uses retrieval time; LRU eviction respects capacity', () async {
    final http = await _fixture();
    var now = DateTime.utc(2026, 12, 14);
    final cache = QueueDurationCache(
      lookup: http.raw,
      clock: () => now,
      maxEntries: 2,
    );
    expect(() => QueueDurationCache(maxEntries: 501), throwsRangeError);
    expect(await cache.lookup([_a]), {_a: 240000});
    final fetchedAt = cache.metadataFor(_a)!.fetchedAt;
    now = now.add(const Duration(hours: 23));
    expect(await cache.lookup([_a]), {_a: 240000});
    expect(cache.metadataFor(_a)!.fetchedAt, fetchedAt);
    expect(http.requests, 1);
    expect(await cache.lookup([_b]), {_b: 180000});
    expect(await cache.lookup([_a]), {_a: 240000}); // LRU touch.
    expect(await cache.lookup([_c]), {_c: 300000});
    expect(cache.metadataFor(_b), isNull); // Evicted.
    now = now.add(const Duration(hours: 1));
    expect(cache.metadataFor(_a), isNull); // Original age reached 24h.
    expect(await cache.lookup([_a]), {_a: 240000});
    expect(cache.metadataFor(_a)!.fetchedAt, now);
    expect(http.requests, 4); // Expired ID required one new request.
  });

  test(
    'failed and malformed responses leave durations unknown and retryable',
    () async {
      final http = await _fixture();
      final cache = QueueDurationCache(lookup: http.raw);
      http.failNext = true;
      expect(await cache.lookup([_a]), isEmpty);
      expect(cache.metadataFor(_a), isNull);
      expect(await cache.lookup([_a]), {_a: 240000});
      expect(http.requests, 2);
      http.durations[_b] = 'PT0S';
      expect(await cache.lookup([_b]), isEmpty);
      expect(cache.metadataFor(_b), isNull);
      http.durations[_b] = 'PT3M';
      expect(await cache.lookup([_b]), {_b: 180000});
    },
  );

  test('known old or invalid metadata is rejected without resetting age', () {
    final now = DateTime.utc(2026, 12, 14);
    final cache = QueueDurationCache(clock: () => now);
    cache.remember(_a, 240000, now.subtract(const Duration(hours: 24)));
    cache.remember(_b, 0, now);
    cache.remember('invalid', 240000, now);
    expect(cache.currentDurations([_a, _b, 'invalid']), isEmpty);
    cache.remember(_a, 240000, now.subtract(const Duration(hours: 1)));
    cache.remember(_a, 999000, now.subtract(const Duration(hours: 2)));
    expect(cache.metadataFor(_a)!.durationMs, 240000);
    expect(
      cache.metadataFor(_a)!.fetchedAt,
      now.subtract(const Duration(hours: 1)),
    );
  });
}
