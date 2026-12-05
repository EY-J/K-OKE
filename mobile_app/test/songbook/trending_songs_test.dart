import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/songbook/trending_songs.dart';
import 'package:koke_mobile/songbook/youtube_search_api.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

String id(int n) => n.toString().padLeft(11, '0');

Map<String, Object?> video(
  int n,
  String title,
  String channel, {
  String category = '10',
  String live = 'none',
}) => {
  'id': id(n),
  'snippet': {
    'title': title,
    'channelTitle': channel,
    'categoryId': category,
    'liveBroadcastContent': live,
  },
};

void main() {
  sqfliteFfiInit();
  final now = DateTime.utc(2026, 11, 28);
  const identity = AndroidApiIdentity(
    'com.koke.mobile',
    '9980943F6EF79F7B2657D24542B27DDED0E8B39',
  );

  test(
    'PH music chart accepts identifiable songs and screens unrelated videos',
    () {
      final songs = eligibleTrendingSongs({
        'items': [
          video(
            1,
            'Mariah Deborah - Na Para Bang (Official Music Video)',
            'Mariah Deborah',
          ),
          video(
            2,
            'Mariah Deborah - Na Para Bang (Official Music Video)',
            'Mariah Deborah',
          ),
          video(3, 'Yakap 2018', 'Panty Droppaz League - Topic'),
          video(11, 'Queen - Bohemian Rhapsody (Official Video)',
              'Queen Official'),
          video(
            4,
            'Jamie Miller - Babydoll (Official Music Video)',
            'JamieMillerVEVO',
          ),
          video(
            5,
            'The Script - The Man Who Can\'t Be Moved (Lyrics)',
            'Bedroom FM',
          ),
          video(6, 'New Tiktok Mashup 2026', 'Kuya Magik'),
          video(7, 'Someone - Song (Reaction)', 'Someone'),
          video(8, 'Someone - Song', 'Wrong Channel'),
          video(9, 'Someone - Song', 'Someone', category: '22'),
          video(10, 'Someone - Song', 'Someone', live: 'live'),
        ],
      });
      expect(songs.map((song) => '${song.title}|${song.artist}'), [
        'Na Para Bang|Mariah Deborah',
        'Yakap 2018|Panty Droppaz League',
        'Bohemian Rhapsody|Queen',
        'Babydoll|Jamie Miller',
      ]);
      expect(songs, hasLength(4));
    },
  );

  test(
    'cache is separate, reused for 24 hours, and expires within 30 days',
    () async {
      final dir = await Directory.systemTemp.createTemp('koke-trending-test-');
      final path = '${dir.path}${Platform.pathSeparator}trending.db';
      addTearDown(() => dir.delete(recursive: true));
      var clock = now;
      var calls = 0;
      Future<Map<String, dynamic>> fetch(
        Uri uri,
        AndroidApiIdentity sender,
      ) async {
        calls++;
        expect(uri.path, '/youtube/v3/videos');
        expect(uri.queryParameters['chart'], 'mostPopular');
        expect(uri.queryParameters['regionCode'], 'PH');
        expect(uri.queryParameters['videoCategoryId'], '10');
        expect(uri.queryParameters['part'], 'snippet');
        expect(uri.queryParameters['maxResults'], '50');
        expect(sender.packageName, identity.packageName);
        return {
          'items': [
            video(
              1,
              'Mariah Deborah - Na Para Bang (Official Music Video)',
              'Mariah Deborah',
            ),
          ],
        };
      }

      var store = await TrendingSongsStore.open(
        factory: databaseFactoryFfi,
        path: path,
      );
      var repo = TrendingSongsRepository(
        store,
        apiKey: 'test-key',
        androidIdentity: () async => identity,
        fetch: fetch,
        clock: () => clock,
      );
      expect((await repo.load()).songs.single.title, 'Na Para Bang');
      expect((await repo.load()).songs, hasLength(1));
      expect(calls, 1);
      await repo.close();

      store = await TrendingSongsStore.open(
        factory: databaseFactoryFfi,
        path: path,
      );
      clock = now.add(const Duration(hours: 25));
      repo = TrendingSongsRepository(
        store,
        apiKey: 'test-key',
        androidIdentity: () async => identity,
        fetch: (_, _) async => throw const SocketException('offline'),
        clock: () => clock,
      );
      final fallback = await repo.load();
      expect(fallback.songs, hasLength(1));
      expect(fallback.unavailable, isTrue);
      await repo.close();

      store = await TrendingSongsStore.open(
        factory: databaseFactoryFfi,
        path: path,
      );
      clock = now.add(const Duration(days: 30));
      expect(await store.read(clock), isNull);
      await store.close();
    },
  );

  test('rotation avoids the prior five when alternatives exist', () {
    final pool = [
      for (var i = 0; i < 12; i++) TrendingSong(id(i), 'Song $i', 'Artist'),
    ];
    final first = selectTrendingSongs(pool, {}, Random(1));
    final second = selectTrendingSongs(
      pool,
      first.map((song) => song.videoId).toSet(),
      Random(2),
    );
    expect(first, hasLength(5));
    expect(second, hasLength(5));
    expect(
      first
          .map((song) => song.videoId)
          .toSet()
          .intersection(second.map((song) => song.videoId).toSet()),
      isEmpty,
    );
  });

  test('missing YouTube key never sends a chart request', () async {
    final store = await TrendingSongsStore.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    final repo = TrendingSongsRepository(
      store,
      apiKey: '',
      androidIdentity: () async => identity,
      fetch: (_, _) async => throw StateError('must not fetch'),
      clock: () => now,
    );
    addTearDown(repo.close);
    expect((await repo.load()).unavailable, isTrue);
  });
}
