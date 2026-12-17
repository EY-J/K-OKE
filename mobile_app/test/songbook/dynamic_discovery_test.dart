import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/songbook/discovery_classifications.dart';
import 'package:koke_mobile/songbook/dynamic_discovery.dart';
import 'package:koke_mobile/songbook/trending_songs.dart';
import 'package:koke_mobile/songbook/youtube_search_api.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const identity = AndroidApiIdentity(
  'com.koke.mobile',
  '9980943F6EF79F7B2657D24542B27DDED0E8B39',
);
String id(int n) => n.toString().padLeft(11, '0');
final opm = discoveryCategories[1];

void main() {
  sqfliteFfiInit();
  final initial = DateTime.utc(2026, 11, 28, 10);

  test('online cache exposes its actual retrieval time for Favorites', () async {
    final directory = await Directory.systemTemp.createTemp('koke-favorite-time-');
    try {
      final store = await DynamicDiscoveryStore.open(
        factory: databaseFactoryFfi,
        path: '${directory.path}${Platform.pathSeparator}discovery.db');
      await store.write(opm.name,
        TrendingSnapshot([TrendingSong(id(1), 'Song', 'Artist')], initial));
      final repository = DynamicDiscoveryRepository(store, apiKey: '',
        clock: () => initial.add(const Duration(days: 1)));
      try {
        final updated = await repository.cachedUpdatedAt(opm);
        expect(updated?.millisecondsSinceEpoch, initial.millisecondsSinceEpoch);
      } finally {
        await repository.close();
      }
    } finally {
      await directory.delete(recursive: true);
    }
  });

  Future<(DynamicDiscoveryStore, Directory)> newStore() async {
    final dir = await Directory.systemTemp.createTemp('koke-discovery-');
    addTearDown(() => dir.delete(recursive: true));
    return (
      await DynamicDiscoveryStore.open(
        factory: databaseFactoryFfi,
        path: '${dir.path}${Platform.pathSeparator}discovery.db',
      ),
      dir,
    );
  }

  test(
    'category query filters and deduplicates official music metadata',
    () async {
      final (store, _) = await newStore();
      final requests = <Uri>[];
      final repo = DynamicDiscoveryRepository(
        store,
        apiKey: 'test-only',
        androidIdentity: () async => identity,
        clock: () => initial,
        fetch: (uri, sender) async {
          requests.add(uri);
          expect(sender.packageName, identity.packageName);
          if (uri.path.endsWith('/search')) {
            expect(uri.queryParameters['part'], 'snippet');
            expect(uri.queryParameters['type'], 'video');
            expect(uri.queryParameters['videoCategoryId'], '10');
            expect(uri.queryParameters['regionCode'], 'PH');
            expect(uri.queryParameters['order'], 'viewCount');
            expect(uri.queryParameters['maxResults'], '50');
            expect(
              uri.queryParameters['q'],
              categoryDiscoveryQueries[opm.name],
            );
            return {
              'items': [
                {
                  'id': {'videoId': id(1)},
                },
                {
                  'id': {'videoId': id(1)},
                },
                {
                  'id': {'videoId': id(2)},
                },
                {
                  'id': {'videoId': id(3)},
                },
              ],
            };
          }
          expect(uri.queryParameters['id'], '${id(1)},${id(2)},${id(3)}');
          return {
            'items': [
              {
                'id': id(3),
                'snippet': {
                  'title': 'Wrong - Reaction',
                  'channelTitle': 'Wrong',
                  'categoryId': '10',
                },
              },
              {
                'id': id(2),
                'snippet': {
                  'title': 'Other - Song (Official Music Video)',
                  'channelTitle': 'Other',
                  'categoryId': '22',
                },
              },
              {
                'id': id(1),
                'snippet': {
                  'title':
                      'Mariah Deborah - Na Para Bang (Official Music Video)',
                  'channelTitle': 'Mariah Deborah',
                  'categoryId': '10',
                },
              },
            ],
          };
        },
      );
      addTearDown(repo.close);
      final result = await repo.load(opm);
      expect(result.songs.map((song) => song.title), ['Na Para Bang']);
      expect(result.unavailable, isFalse);
      expect(requests, hasLength(2));
    },
  );

  test('72-hour cache and stale offline fallback', () async {
    final (store, _) = await newStore();
    var now = initial;
    await store.write(
      opm.name,
      TrendingSnapshot([
        TrendingSong(id(1), 'Na Para Bang', 'Mariah Deborah'),
      ], now),
    );
    for (final category in discoveryCategories.skip(2)) {
      await store.write(category.name, TrendingSnapshot(const [], now));
    }
    var calls = 0;
    final repo = DynamicDiscoveryRepository(
      store,
      apiKey: 'test-only',
      androidIdentity: () async => identity,
      clock: () => now,
      fetch: (_, _) async {
        calls++;
        throw const SocketException('offline');
      },
    );
    addTearDown(repo.close);
    expect((await repo.load(opm)).songs, hasLength(1));
    now = initial.add(const Duration(hours: 71, minutes: 59));
    expect((await repo.load(opm)).songs, hasLength(1));
    expect(calls, 0);
    now = initial.add(const Duration(hours: 72));
    final fallback = await repo.load(opm);
    expect(fallback.songs, hasLength(1));
    expect(fallback.unavailable, isTrue);
    expect(calls, 1);
    now = initial.add(const Duration(days: 30));
    expect(await store.read(opm.name, now), isNull);
  });

  test('daily cap survives restart and resets next UTC day', () async {
    final (store, dir) = await newStore();
    final reservations = await Future.wait(
      List.generate(7, (_) => store.reserveSearch(initial)),
    );
    expect(reservations.where((accepted) => accepted).length, 6);
    await store.close();
    final reopened = await DynamicDiscoveryStore.open(
      factory: databaseFactoryFfi,
      path: '${dir.path}${Platform.pathSeparator}discovery.db',
    );
    addTearDown(reopened.close);
    expect(await reopened.reserveSearch(initial), isFalse);
    expect(
      await reopened.reserveSearch(initial.add(const Duration(days: 1))),
      isTrue,
    );
  });

  test('category phrases differ but searches share one budget', () async {
    final (store, _) = await newStore();
    final queries = <String>[];
    final repo = DynamicDiscoveryRepository(
      store,
      apiKey: 'test-only',
      androidIdentity: () async => identity,
      clock: () => initial,
      fetch: (uri, _) async {
        queries.add(uri.queryParameters['q']!);
        return {'items': []};
      },
    );
    addTearDown(repo.close);
    for (final category in discoveryCategories.skip(1).take(4)) {
      expect((await repo.load(category)).songs, isEmpty);
    }
    expect(queries, hasLength(4));
    expect(queries.toSet(), hasLength(4));
  });
  test('all seven category caches populate across two daily budgets', () async {
    final (store, _) = await newStore();
    var now = initial;
    final searched = <String>[];
    final repo = DynamicDiscoveryRepository(
      store,
      apiKey: 'test-only',
      androidIdentity: () async => identity,
      clock: () => now,
      fetch: (uri, _) async {
        searched.add(uri.queryParameters['q']!);
        return {'items': []};
      },
    );
    addTearDown(repo.close);
    final categories = discoveryCategories.skip(1).toList();
    for (final category in categories) {
      await repo.load(category);
    }
    expect(searched, hasLength(6));
    now = initial.add(const Duration(days: 1));
    for (final category in categories) {
      await repo.load(category);
    }
    expect(searched, hasLength(7));
    expect(searched.toSet(), hasLength(7));
  });
  test(
    'concurrent loads coalesce and quota errors pause further searches',
    () async {
      final (store, _) = await newStore();
      var calls = 0;
      final repo = DynamicDiscoveryRepository(
        store,
        apiKey: 'test-only',
        androidIdentity: () async => identity,
        clock: () => initial,
        fetch: (_, _) async {
          calls++;
          throw const YouTubeSearchException(
            YouTubeSearchFailure.dailyQuotaExceeded,
            'Quota exceeded',
          );
        },
      );
      addTearDown(repo.close);
      final results = await Future.wait([repo.load(opm), repo.load(opm)]);
      expect(results.every((result) => result.unavailable), isTrue);
      expect(calls, 1);
      expect((await repo.load(discoveryCategories[2])).unavailable, isTrue);
      expect(calls, 1);
    },
  );
  test('cached category pool is read without discovery API requests', () async {
    final (store, _) = await newStore();
    await store.write(
      opm.name,
      TrendingSnapshot([TrendingSong(id(8), 'Cached song', 'Artist')], initial),
    );
    final repo = DynamicDiscoveryRepository(
      store,
      apiKey: 'test-only',
      androidIdentity: () async => throw StateError('no identity request'),
      clock: () => initial,
      fetch: (_, _) async => throw StateError('no network request'),
    );
    addTearDown(repo.close);
    expect((await repo.cached(opm)).single.title, 'Cached song');
  });

  test('daily quota keeps stale pools and pauses across UTC midnight', () async {
    final (store, _) = await newStore();
    var now = DateTime.utc(2026, 11, 28, 23, 30);
    for (final name in categoryDiscoveryQueries.keys) {
      await store.write(name, TrendingSnapshot(
        [TrendingSong(id(8), 'Cached song', 'Artist')],
        now.subtract(const Duration(days: 4)),
      ));
    }
    var calls = 0;
    final repo = DynamicDiscoveryRepository(
      store, apiKey: 'test-only', androidIdentity: () async => identity,
      clock: () => now,
      fetch: (_, _) async {
        calls++;
        throw const YouTubeSearchException(
          YouTubeSearchFailure.dailyQuotaExceeded, 'Daily quota',
        );
      },
    );
    addTearDown(repo.close);
    final first = await repo.load(opm);
    expect(first.unavailable, isTrue);
    expect(first.songs.single.title, 'Cached song');
    expect(calls, 1);
    now = now.add(const Duration(hours: 1)); // New UTC day, same Pacific day.
    final second = await repo.load(discoveryCategories[2]);
    expect(second.songs.single.title, 'Cached song');
    expect(calls, 1);
    now = DateTime.utc(2026, 11, 29, 8, 1); // After Pacific reset.
    await repo.load(discoveryCategories[2]);
    expect(calls, 2);
  });
}
