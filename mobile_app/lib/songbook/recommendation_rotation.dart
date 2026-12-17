import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

enum RecommendationSource { online, songbook }

/// A source entry and the signals used only to order recommendations.
class RecommendationOption<T> {
  const RecommendationOption({
    required this.value,
    required this.id,
    required this.songKey,
    required this.popularity,
    this.relevance = 1,
  });

  final T value;
  final String id;
  final String songKey;
  final double popularity;
  final double relevance;
}

class _Exposure {
  _Exposure(
    this.category,
    this.id,
    this.songKey,
    this.count,
    this.launch,
    this.sequence,
    this.source,
    this.shownAtMs,
  );
  final String category;
  final String id;
  final String songKey;
  int count;
  int launch;
  int sequence;
  RecommendationSource source;
  int shownAtMs;
}

/// Anonymous, local display history. The underlying recommendation pools stay
/// in their existing Songbook and YouTube caches.
class RecommendationRotationStore {
  RecommendationRotationStore._(
    this._db,
    this._random,
    this._launch,
    this._sequence,
    this._history,
    this._nextSource,
  );

  final Database? _db;
  final Random _random;
  final int _launch;
  int _sequence;
  final Map<String, _Exposure> _history;
  final Map<String, RecommendationSource> _nextSource;
  final Map<String, Set<String>> _previous = {};
  Future<void> _writes = Future.value();

  static String _key(String category, String id) => '$category|$id';

  static RecommendationRotationStore memory({Random? random}) =>
      RecommendationRotationStore._(null, random ?? Random(), 1, 0, {}, {});

  static Future<RecommendationRotationStore> open({
    DatabaseFactory? factory,
    String? path,
    Random? random,
  }) async {
    final selectedFactory = factory ?? databaseFactory;
    final selectedPath =
        path ??
        '${await selectedFactory.getDatabasesPath()}${Platform.pathSeparator}koke_recommendation_exposure.db';
    final db = await selectedFactory.openDatabase(
      selectedPath,
      options: OpenDatabaseOptions(
        version: 3,
        onConfigure: (db) async => db.execute('PRAGMA secure_delete = ON'),
        onUpgrade: (db, oldVersion, _) async {
          if (oldVersion < 2) {
            await db.execute(
              'CREATE TABLE category_source ('
              'category TEXT PRIMARY KEY, next_source TEXT NOT NULL)',
            );
          }
          if (oldVersion < 3) {
            await db.execute("ALTER TABLE exposure ADD COLUMN source TEXT NOT NULL DEFAULT 'unknown'");
            await db.execute('ALTER TABLE exposure ADD COLUMN shown_at_ms INTEGER NOT NULL DEFAULT 0');
            // Old exposure keys may contain YouTube IDs or derived titles with
            // no retrieval timestamp. This disposable display history cannot
            // be aged reliably, so start it fresh without touching song pools.
            await db.delete('exposure');
          }
        },
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE exposure_meta (id INTEGER PRIMARY KEY CHECK (id = 1), '
            'launch INTEGER NOT NULL, sequence INTEGER NOT NULL)',
          );
          await db.insert('exposure_meta', {
            'id': 1,
            'launch': 0,
            'sequence': 0,
          });
          await db.execute(
            'CREATE TABLE category_source ('
            'category TEXT PRIMARY KEY, next_source TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE exposure (category TEXT NOT NULL, item_id TEXT NOT NULL, '
            'song_key TEXT NOT NULL, shown_count INTEGER NOT NULL, '
            "last_launch INTEGER NOT NULL, last_sequence INTEGER NOT NULL, "
            "source TEXT NOT NULL, shown_at_ms INTEGER NOT NULL, "
            'PRIMARY KEY(category, item_id))',
          );
        },
      ),
    );
    try {
      final cutoff = DateTime.now().toUtc().subtract(const Duration(days: 30))
          .millisecondsSinceEpoch;
      await db.delete('exposure', where: "source = 'online' AND shown_at_ms <= ?",
        whereArgs: [cutoff]);
      final meta = await db.transaction((txn) async {
        final rows = await txn.query('exposure_meta', where: 'id = 1');
        final launch = (rows.single['launch'] as int) + 1;
        await txn.update('exposure_meta', {'launch': launch}, where: 'id = 1');
        return (launch, rows.single['sequence'] as int);
      });
      final rows = await db.query('exposure');
      final sourceRows = await db.query('category_source');
      final nextSource = <String, RecommendationSource>{
        for (final row in sourceRows)
          if (row['next_source'] == 'online' ||
              row['next_source'] == 'songbook')
            row['category'] as String: row['next_source'] == 'online'
                ? RecommendationSource.online
                : RecommendationSource.songbook,
      };
      final history = <String, _Exposure>{
        for (final row in rows)
          _key(row['category'] as String, row['item_id'] as String): _Exposure(
            row['category'] as String,
            row['item_id'] as String,
            row['song_key'] as String,
            row['shown_count'] as int,
            row['last_launch'] as int,
            row['last_sequence'] as int,
            row['source'] == 'online'
                ? RecommendationSource.online : RecommendationSource.songbook,
            row['shown_at_ms'] as int,
          ),
      };
      return RecommendationRotationStore._(
        db,
        random ?? Random.secure(),
        meta.$1,
        meta.$2,
        history,
        nextSource,
      );
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  /// An unavailable source does not consume its next turn.
  RecommendationSource? chooseSource(
    String category, {
    required bool onlineAvailable,
    required bool songbookAvailable,
  }) {
    if (!onlineAvailable && !songbookAvailable) return null;
    final next = _nextSource[category] ?? RecommendationSource.online;
    if (!onlineAvailable) return RecommendationSource.songbook;
    if (!songbookAvailable) return RecommendationSource.online;
    final selected = next;
    final following = selected == RecommendationSource.online
        ? RecommendationSource.songbook
        : RecommendationSource.online;
    _nextSource[category] = following;
    if (_db != null) {
      _writes = _writes.then(
        (_) => _db
            .insert('category_source', {
              'category': category,
              'next_source': following.name,
            }, conflictAlgorithm: ConflictAlgorithm.replace)
            .then((_) {}),
      );
      unawaited(_writes.catchError((Object _) {}));
    }
    return selected;
  }

  /// Selects at most five distinct songs synchronously, so the visible card
  /// never changes halfway through its appearance.
  List<T> select<T>(String category, List<RecommendationOption<T>> source,
      {RecommendationSource recommendationSource = RecommendationSource.songbook}) {
    final seenIds = <String>{};
    final seenSongs = <String>{};
    final available = [
      for (final option in source)
        if (seenIds.add(option.id) && seenSongs.add(option.songKey)) option,
    ];
    final selected = <RecommendationOption<T>>[];
    final previous = _previous[category] ?? const <String>{};
    final recentKeys = _history.values.toList()
      ..sort((a, b) => b.sequence.compareTo(a.sequence));
    final recentSongs = recentKeys
        .take(50)
        .map((entry) => entry.songKey)
        .toSet();

    while (selected.length < 5 && available.isNotEmpty) {
      final slots = 5 - selected.length;
      var pool = available;
      final unseen = pool
          .where((item) => !_history.containsKey(_key(category, item.id)))
          .toList();
      if (unseen.isNotEmpty) {
        pool = unseen;
      } else {
        final notPrevious = pool
            .where(
              (item) =>
                  !previous.contains(item.id) &&
                  _history[_key(category, item.id)]?.launch != _launch - 1,
            )
            .toList();
        if (notPrevious.length >= slots) {
          pool = notPrevious;
        } else {
          final notImmediate = pool
              .where((item) => !previous.contains(item.id))
              .toList();
          if (notImmediate.isNotEmpty) pool = notImmediate;
        }
      }
      final varied = pool
          .where((item) => !recentSongs.contains(item.songKey))
          .toList();
      if (varied.isNotEmpty) pool = varied;

      double weight(RecommendationOption<T> item) {
        final count = _history[_key(category, item.id)]?.count ?? 0;
        final popularity = item.popularity.clamp(0.1, 10.0);
        final relevance = item.relevance.clamp(0.1, 10.0);
        return popularity * relevance / (1 + count * 0.45);
      }

      final total = pool.fold<double>(0, (sum, item) => sum + weight(item));
      var roll = _random.nextDouble() * total;
      var chosen = pool.last;
      for (final item in pool) {
        roll -= weight(item);
        if (roll < 0) {
          chosen = item;
          break;
        }
      }
      selected.add(chosen);
      available.remove(chosen);
    }

    _previous[category] = selected.map((item) => item.id).toSet();
    final changed = <_Exposure>[];
    for (final item in selected) {
      final key = _key(category, item.id);
      final exposure = _history.putIfAbsent(
        key,
        () => _Exposure(category, item.id, item.songKey, 0, 0, 0,
          recommendationSource, 0),
      );
      exposure.count++;
      exposure.launch = _launch;
      exposure.sequence = ++_sequence;
      exposure.source = recommendationSource;
      exposure.shownAtMs = DateTime.now().toUtc().millisecondsSinceEpoch;
      changed.add(
        _Exposure(
          category,
          item.id,
          item.songKey,
          exposure.count,
          exposure.launch,
          exposure.sequence,
          exposure.source,
          exposure.shownAtMs,
        ),
      );
    }
    if (_db != null && changed.isNotEmpty) {
      final lastSequence = _sequence;
      _writes = _writes.then((_) async {
        await _db.transaction((txn) async {
          for (final item in changed) {
            await txn.insert('exposure', {
              'category': item.category,
              'item_id': item.id,
              'song_key': item.songKey,
              'shown_count': item.count,
              'last_launch': item.launch,
              'last_sequence': item.sequence,
              'source': item.source.name,
              'shown_at_ms': item.shownAtMs,
            }, conflictAlgorithm: ConflictAlgorithm.replace);
          }
          await txn.update('exposure_meta', {
            'sequence': lastSequence,
          }, where: 'id = 1');
        });
      });
      unawaited(_writes.catchError((Object _) {}));
    }
    return List.unmodifiable(selected.map((item) => item.value));
  }

  Future<void> flush() => _writes;

  Future<void> close() async {
    await _writes;
    await _db?.close();
  }
}
