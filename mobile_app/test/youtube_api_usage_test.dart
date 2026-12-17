import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/songbook/trending_songs.dart';
import 'package:koke_mobile/songbook/youtube_api_usage.dart';
import 'package:koke_mobile/songbook/youtube_search_api.dart';

const _identity = AndroidApiIdentity(
  'com.koke.mobile', '00112233445566778899AABBCCDDEEFF00112233',
);

void main() {
  setUp(() => YouTubeApiUsage.instance.resetForTest());

  test('daily search failure blocks further search attempts, not videos', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var searches = 0;
    var videos = 0;
    server.listen((request) async {
      if (request.uri.path.endsWith('/search')) {
        searches++;
        request.response.statusCode = 403;
        request.response.write(jsonEncode({
          'error': {'errors': [{'reason': 'dailyLimitExceeded'}]},
        }));
      } else {
        videos++;
        request.response.write('{"items":[]}');
      }
      await request.response.close();
    });
    final endpoint = Uri.parse('http://127.0.0.1:${server.port}');
    final api = YouTubeSearchApi(
      apiKey: 'fixture-only', androidIdentity: () async => _identity,
      endpoint: endpoint.replace(path: '/youtube/v3/search'),
    );
    await expectLater(api.search('song'), throwsA(isA<YouTubeSearchException>()
        .having((error) => error.kind, 'kind',
            YouTubeSearchFailure.dailyQuotaExceeded)));
    await expectLater(api.search('another song'),
        throwsA(isA<YouTubeSearchException>()));
    expect(searches, 1);
    expect(YouTubeApiUsage.instance.snapshot['search.attempts'], 1);
    expect(YouTubeApiUsage.instance.snapshot['search.quotaResponses'], 1);
    expect(YouTubeApiUsage.instance.snapshot['manualSearch.retries'], isNull);
    expect(await fetchYouTubeMetadata(
      endpoint.replace(path: '/youtube/v3/videos'), _identity,
    ), containsPair('items', isEmpty));
    expect(videos, 1);
    expect(YouTubeApiUsage.instance.snapshot['videos.attempts'], 1);
  });

  test('rate limits, generic quota and auth errors remain distinct', () {
    YouTubeSearchException error(String reason) => classifyYouTubeApiError(
      403, jsonEncode({'error': {'errors': [{'reason': reason}]}}),
    );
    expect(error('rateLimitExceeded').kind, YouTubeSearchFailure.rateLimited);
    expect(error('quotaExceeded').kind,
        YouTubeSearchFailure.dailyQuotaExceeded);
    expect(error('dailyLimitExceeded').kind,
        YouTubeSearchFailure.dailyQuotaExceeded);
    expect(error('API_KEY_ANDROID_APP_BLOCKED').kind,
        YouTubeSearchFailure.androidAppBlocked);
    observeYouTubeApiFailure(YouTubeRequestKind.search,
        error('API_KEY_ANDROID_APP_BLOCKED'));
    expect(YouTubeApiUsage.instance.isBlocked(YouTubeRequestKind.search), isFalse);
    observeYouTubeApiFailure(YouTubeRequestKind.search,
        error('rateLimitExceeded'));
    expect(YouTubeApiUsage.instance.isBlocked(YouTubeRequestKind.search), isTrue);
    expect(YouTubeApiUsage.instance.isBlocked(YouTubeRequestKind.videos), isFalse);
  });

  test('shared metadata transport attributes actual attempts to their caller', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var received = 0;
    server.listen((request) async {
      received++;
      request.response.write('{"items":[]}');
      await request.response.close();
    });
    final uri = Uri.parse('http://127.0.0.1:${server.port}/youtube/v3/videos');
    for (final source in [
      YouTubeRequestSource.discover,
      YouTubeRequestSource.trending,
      YouTubeRequestSource.metadataRefresh,
    ]) {
      await fetchYouTubeMetadata(uri, _identity, source: source);
      expect(YouTubeApiUsage.instance.snapshot['${source.name}.attempts'], 1);
    }
    expect(received, 3);
    expect(YouTubeApiUsage.instance.snapshot['videos.attempts'], 3);
  });

  test('temporary server failure keeps one bounded search retry', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var received = 0;
    server.listen((request) async {
      received++;
      if (received == 1) request.response.statusCode = 503;
      request.response.write(received == 1 ? '{}' : '{"items":[]}');
      await request.response.close();
    });
    final api = YouTubeSearchApi(
      apiKey: 'fixture-only', androidIdentity: () async => _identity,
      endpoint: Uri.parse(
          'http://127.0.0.1:${server.port}/youtube/v3/search'),
    );
    expect(await api.search('song'), isEmpty);
    expect(received, 2);
    expect(YouTubeApiUsage.instance.snapshot['search.attempts'], 2);
    expect(YouTubeApiUsage.instance.snapshot['manualSearch.retries'], 1);
  });

  test('Pacific daily reset handles standard and daylight time', () {
    expect(nextPacificMidnightUtc(DateTime.utc(2026, 1, 15, 12)),
        DateTime.utc(2026, 1, 16, 8));
    expect(nextPacificMidnightUtc(DateTime.utc(2026, 7, 15, 12)),
        DateTime.utc(2026, 7, 16, 7));
    expect(nextPacificMidnightUtc(DateTime.utc(2026, 3, 8, 9)),
        DateTime.utc(2026, 3, 9, 7));
  });

  test('local diagnostics use fixed keys and saturating counts', () {
    final usage = YouTubeApiUsage.instance;
    for (var index = 0; index < 1000001; index++) {
      usage.recordRequest(YouTubeRequestKind.search,
          YouTubeRequestSource.manualSearch);
    }
    expect(usage.snapshot['search.attempts'], 1000000);
    expect(usage.snapshot.keys,
        containsAll(['search.attempts', 'manualSearch.attempts']));
    expect(usage.snapshot.keys.length, 2);
  });
}
