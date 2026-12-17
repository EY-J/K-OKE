import 'dart:convert';
import 'dart:io';

import 'package:sqflite/sqflite.dart';

import 'discovery_classifications.dart';
import 'trending_songs.dart';
import 'youtube_search_api.dart';
import 'youtube_api_usage.dart';

const categoryCacheLifetime = Duration(hours: 72);
const dailyDiscoverySearchLimit = 6;
const _failureRetry = Duration(minutes: 15);

/// Search phrases are discovery signals, never proof of genre or origin.
const categoryDiscoveryQueries = <String, String>{
  'OPM Favorites': 'OPM Filipino hits official music video',
  'International Hits': 'international hit songs official music video',
  'Love Songs': 'popular love songs official music video',
  'Duets': 'popular duet songs official music video',
  '80s & 90s Classics': '80s 90s classic hits official music video',
  'Pop & Rock': 'popular pop rock songs official music video',
  'Christmas Favorites': 'popular Christmas songs official music video',
};

class CategoryRecommendations {
  const CategoryRecommendations(this.songs, {this.unavailable = false});
  final List<TrendingSong> songs;
  final bool unavailable;
}

abstract class DynamicDiscoveryAccess {
  Future<CategoryRecommendations> load(DiscoveryCategory category);
  Future<List<TrendingSong>> cached(DiscoveryCategory category) async =>
      const [];
  Future<DateTime?> cachedUpdatedAt(DiscoveryCategory category) async => null;
  Future<void> close();
}

class DynamicDiscoveryStore {
  DynamicDiscoveryStore._(this.db);
  final Database db;

  static Future<DynamicDiscoveryStore> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final selectedFactory = factory ?? databaseFactory;
    final selectedPath =
        path ??
        '${await selectedFactory.getDatabasesPath()}${Platform.pathSeparator}koke_dynamic_discovery.db';
    final db = await selectedFactory.openDatabase(
      selectedPath,
      options: OpenDatabaseOptions(
        version: 2,
        onConfigure: (db) async => db.execute('PRAGMA secure_delete = ON'),
        onUpgrade: (db, oldVersion, _) async {
          if (oldVersion < 2) {
            await db.execute(
              'CREATE TABLE category_attempt (category TEXT PRIMARY KEY, attempt_ms INTEGER NOT NULL)',
            );
          }
        },
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE category_pool ('
            'category TEXT PRIMARY KEY, updated_ms INTEGER NOT NULL, '
            'songs_json TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE discovery_budget ('
            'day_key TEXT PRIMARY KEY, requests INTEGER NOT NULL, '
            'pause_until_ms INTEGER NOT NULL DEFAULT 0)',
          );
          await db.execute(
            'CREATE TABLE category_attempt ('
            'category TEXT PRIMARY KEY, attempt_ms INTEGER NOT NULL)',
          );
        },
      ),
    );
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await db.delete(
      'category_pool',
      where: 'updated_ms <= ? OR updated_ms > ?',
      whereArgs: [nowMs - trendingMaximumRetention.inMilliseconds, nowMs],
    );
    return DynamicDiscoveryStore._(db);
  }

  Future<TrendingSnapshot?> read(String category, DateTime now) async {
    final rows = await db.query(
      'category_pool',
      where: 'category = ?',
      whereArgs: [category],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final updatedAt = DateTime.fromMillisecondsSinceEpoch(
      rows.single['updated_ms'] as int,
    );
    if (updatedAt.isAfter(now) ||
        now.difference(updatedAt) >= trendingMaximumRetention) {
      await db.delete(
        'category_pool',
        where: 'category = ?',
        whereArgs: [category],
      );
      return null;
    }
    try {
      final raw = jsonDecode(rows.single['songs_json'] as String) as List;
      final songs = raw
          .whereType<Map>()
          .map((item) => TrendingSong.fromJson(Map<String, dynamic>.from(item)))
          .whereType<TrendingSong>()
          .take(50)
          .toList(growable: false);
      return TrendingSnapshot(songs, updatedAt);
    } catch (_) {
      await db.delete(
        'category_pool',
        where: 'category = ?',
        whereArgs: [category],
      );
      return null;
    }
  }

  Future<void> write(String category, TrendingSnapshot snapshot) async {
    await db.insert('category_pool', {
      'category': category,
      'updated_ms': snapshot.updatedAt!.millisecondsSinceEpoch,
      'songs_json': jsonEncode(
        snapshot.songs.map((song) => song.toJson()).toList(),
      ),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static String _dayKey(DateTime now) {
    final utc = now.toUtc();
    return '${utc.year}-${utc.month.toString().padLeft(2, '0')}-${utc.day.toString().padLeft(2, '0')}';
  }

  /// Missing caches take turns before populated pools are refreshed.
  Future<bool> shouldFetch(String category, DateTime now, bool hasPool) async {
    final rows = await db.query(
      'category_pool',
      columns: ['category', 'updated_ms'],
    );
    final present = <String>{
      for (final row in rows)
        if (now.millisecondsSinceEpoch - (row['updated_ms'] as int) <
            trendingMaximumRetention.inMilliseconds)
          row['category'] as String,
    };
    final missing = categoryDiscoveryQueries.keys
        .where((name) => !present.contains(name))
        .toList();
    final attempts = await db.query('category_attempt');
    final attemptedAt = {
      for (final row in attempts)
        row['category'] as String: row['attempt_ms'] as int,
    };
    if (hasPool) {
      // A failed missing category gets priority for one pass, but must not
      // starve the normal 72-hour refresh of already populated categories.
      return missing.every(
        (name) =>
            now.millisecondsSinceEpoch - (attemptedAt[name] ?? 0) <
            categoryCacheLifetime.inMilliseconds,
      );
    }
    if (!missing.contains(category)) return true;
    final order = categoryDiscoveryQueries.keys.toList();
    missing.sort((a, b) {
      final compare = (attemptedAt[a] ?? 0).compareTo(attemptedAt[b] ?? 0);
      return compare != 0
          ? compare
          : order.indexOf(a).compareTo(order.indexOf(b));
    });
    return missing.first == category;
  }

  /// Reserve before network use so concurrent category loads cannot exceed the cap.
  Future<bool> reserveSearch(DateTime now, {String? category}) =>
      db.transaction((txn) async {
        final pauses = await txn.rawQuery(
          'SELECT MAX(pause_until_ms) AS until_ms FROM discovery_budget',
        );
        if (now.millisecondsSinceEpoch <
            ((pauses.single['until_ms'] as int?) ?? 0)) {
          return false;
        }
        final day = _dayKey(now);
        final rows = await txn.query(
          'discovery_budget',
          where: 'day_key = ?',
          whereArgs: [day],
          limit: 1,
        );
        final count = rows.isEmpty ? 0 : rows.single['requests'] as int;
        final pause = rows.isEmpty ? 0 : rows.single['pause_until_ms'] as int;
        if (count >= dailyDiscoverySearchLimit ||
            now.millisecondsSinceEpoch < pause) {
          return false;
        }
        await txn.insert('discovery_budget', {
          'day_key': day,
          'requests': count + 1,
          'pause_until_ms': pause,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        if (category != null) {
          await txn.insert('category_attempt', {
            'category': category,
            'attempt_ms': now.millisecondsSinceEpoch,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        return true;
      });

  Future<void> pauseUntil(DateTime now, DateTime until) async {
    final day = _dayKey(now);
    await db.update(
      'discovery_budget',
      {'pause_until_ms': until.millisecondsSinceEpoch},
      where: 'day_key = ?',
      whereArgs: [day],
    );
  }

  Future<void> close() => db.close();
}

class DynamicDiscoveryRepository implements DynamicDiscoveryAccess {
  DynamicDiscoveryRepository(
    this.store, {
    required this.apiKey,
    AndroidIdentityProvider? androidIdentity,
    TrendingFetch? fetch,
    DateTime Function()? clock,
  }) : _identity = androidIdentity ?? installedAndroidIdentity,
       _fetch = fetch ?? ((uri, identity) => fetchYouTubeMetadata(
         uri, identity, source: YouTubeRequestSource.discover,
       )),
       _clock = clock ?? DateTime.now;

  final DynamicDiscoveryStore store;
  final String apiKey;
  final AndroidIdentityProvider _identity;
  final TrendingFetch _fetch;
  final DateTime Function() _clock;
  final _pending = <String, Future<CategoryRecommendations>>{};
  final _lastFailure = <String, DateTime>{};

  static Future<DynamicDiscoveryRepository> open() async =>
      DynamicDiscoveryRepository(
        await DynamicDiscoveryStore.open(),
        apiKey: const String.fromEnvironment('YOUTUBE_API_KEY'),
      );

  @override
  Future<List<TrendingSong>> cached(DiscoveryCategory category) async =>
      (await store.read(category.name, _clock()))?.songs ?? const [];

  @override
  Future<DateTime?> cachedUpdatedAt(DiscoveryCategory category) async =>
      (await store.read(category.name, _clock()))?.updatedAt;

  @override
  Future<CategoryRecommendations> load(DiscoveryCategory category) {
    if (_pending.containsKey(category.name)) {
      YouTubeApiUsage.instance.recordDeduplicated(YouTubeRequestSource.discover);
      return _pending[category.name]!;
    }
    return _pending[category.name] = _load(category).whenComplete(() {
      _pending.remove(category.name);
    });
  }

  Future<CategoryRecommendations> _load(DiscoveryCategory category) async {
    final phrase = categoryDiscoveryQueries[category.name];
    if (phrase == null) return const CategoryRecommendations([]);
    final now = _clock();
    final cached = await store.read(category.name, now);
    if (cached != null &&
        now.difference(cached.updatedAt!) < categoryCacheLifetime) {
      YouTubeApiUsage.instance.recordCacheHit(YouTubeRequestSource.discover);
      return CategoryRecommendations(cached.songs);
    }
    YouTubeApiUsage.instance.recordCacheMiss(YouTubeRequestSource.discover);
    final fallback = CategoryRecommendations(
      cached?.songs ?? const [],
      unavailable: true,
    );
    if (apiKey.trim().isEmpty ||
        YouTubeApiUsage.instance.isBlocked(YouTubeRequestKind.search) ||
        YouTubeApiUsage.instance.isBlocked(YouTubeRequestKind.videos) ||
        (_lastFailure[category.name] != null &&
            now.difference(_lastFailure[category.name]!) < _failureRetry)) {
      return fallback;
    }
    try {
      final identity = await _identity();
      if (!await store.shouldFetch(category.name, now, cached != null)) {
        return fallback;
      }
      if (!await store.reserveSearch(now, category: category.name)) {
        return fallback;
      }
      final searchUri = Uri.https('www.googleapis.com', '/youtube/v3/search', {
        'part': 'snippet',
        'type': 'video',
        'videoCategoryId': '10',
        'regionCode': 'PH',
        'order': 'viewCount',
        'maxResults': '50',
        'q': phrase,
        'key': apiKey,
      });
      final response = await _fetch(searchUri, identity);
      final items = response['items'];
      if (items is! List) {
        throw const FormatException('Invalid search response');
      }
      final ids = <String>[];
      for (final item in items) {
        if (item is! Map || item['id'] is! Map) continue;
        final id = (item['id'] as Map)['videoId'];
        if (id is String &&
            RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id) &&
            !ids.contains(id)) {
          ids.add(id);
        }
      }
      if (ids.isEmpty) {
        await store.write(category.name, TrendingSnapshot(const [], now));
        return fallback;
      }
      final detailsUri = Uri.https('www.googleapis.com', '/youtube/v3/videos', {
        'part': 'snippet',
        'id': ids.join(','),
        'key': apiKey,
      });
      final details = await _fetch(detailsUri, identity);
      final detailItems = details['items'];
      if (detailItems is! List) {
        throw const FormatException('Invalid video details');
      }
      final byId = <String, dynamic>{
        for (final item in detailItems)
          if (item is Map && item['id'] is String) item['id'] as String: item,
      };
      final songs = eligibleTrendingSongs({
        'items': [
          for (final id in ids)
            if (byId.containsKey(id)) byId[id],
        ],
      });
      if (songs.isEmpty) {
        await store.write(category.name, TrendingSnapshot(const [], now));
        return fallback;
      }
      await store.write(category.name, TrendingSnapshot(songs, now));
      return CategoryRecommendations(songs);
    } on YouTubeSearchException catch (error) {
      _lastFailure[category.name] = now;
      if (error.kind == YouTubeSearchFailure.dailyQuotaExceeded) {
        await store.pauseUntil(
          now,
          nextPacificMidnightUtc(now),
        );
      }
      return fallback;
    } catch (_) {
      _lastFailure[category.name] = now;
      return fallback;
    }
  }

  @override
  Future<void> close() => store.close();
}
