import 'dart:math';

import 'package:sqflite/sqflite.dart';

import 'discovery_classifications.dart';
import 'songbook_repository.dart';

export 'discovery_classifications.dart';

abstract class DiscoveryReader {
  /// Called once per fresh Home instance, not on ordinary widget rebuilds.
  Future<Map<String, List<SongbookEntry>>> recommendationsForLaunch();
  Future<List<SongbookEntry>> featured(DiscoveryCategory category);
  Future<void> recordSelection(String songId);
  Future<void> recordQueueAddition(String songId);
  Future<void> close();
}

class DiscoveryRepository implements DiscoveryReader {
  DiscoveryRepository(this.songbook, {Random? random})
    : _random = random ?? Random.secure();

  final SongbookRepository songbook;
  final Random _random;
  Database get db => songbook.db;

  static Future<DiscoveryRepository> open() async =>
      DiscoveryRepository(await SongbookRepository.open());

  Future<Map<String, Map<String, Object?>>> _rows(
    DatabaseExecutor executor,
    Iterable<String> ids,
  ) async {
    final uniqueIds = ids.toSet().toList();
    if (uniqueIds.isEmpty) return {};
    final rows = await executor.rawQuery('''
      SELECT s.id, s.original_number, s.title, s.artist, s.category,
        s.source_page,
        (SELECT group_concat(r.original_number, ',') FROM songbook_reference r
          WHERE r.song_id = s.id) AS source_numbers,
        COALESCE(u.selected_count, 0) selected_count,
        COALESCE(u.queued_count, 0) queued_count
      FROM songbook_song s LEFT JOIN discovery_usage u ON u.song_id = s.id
      WHERE s.id IN (${List.filled(uniqueIds.length, '?').join(',')})
    ''', uniqueIds);
    return {for (final row in rows) row['id'] as String: row};
  }

  List<DiscoveryPick> _eligible(
    DiscoveryCategory category,
    Map<String, Map<String, Object?>> rows,
  ) => [
    for (final pick in category.picks)
      if (rows[pick.id] != null &&
          (category.sourceCategory == null ||
              rows[pick.id]!['category'] == category.sourceCategory))
        pick,
  ];

  @override
  Future<List<SongbookEntry>> featured(DiscoveryCategory category) async {
    final rows = await _rows(db, category.picks.map((pick) => pick.id));
    final curated = [
      for (final pick in _eligible(category, rows))
        SongbookEntry.fromRow(rows[pick.id]!),
    ];
    // The PDF's explicit OPM/International labels support a wider offline
    // pool. Other themes have no reliable catalog-wide genre/era labels.
    if (category.name != 'OPM Favorites' &&
        category.name != 'International Hits') {
      return curated;
    }
    final extras = await db.rawQuery(
      '''
      SELECT s.id, s.original_number, s.title, s.artist, s.category,
        s.source_page,
        (SELECT group_concat(r.original_number, ',')
          FROM songbook_reference r WHERE r.song_id = s.id) AS source_numbers
      FROM songbook_song s
      WHERE s.category = ? AND trim(s.artist) <> ''
        AND trim(s.title) <> ''
      ORDER BY RANDOM() LIMIT 60
    ''',
      [category.sourceCategory],
    );
    final seen = curated.map((song) => song.id).toSet();
    return [
      ...curated,
      for (final row in extras)
        if (seen.add(row['id'] as String)) SongbookEntry.fromRow(row),
    ].take(50).toList(growable: false);
  }

  DiscoveryPick? _choose(
    List<DiscoveryPick> candidates,
    Map<String, Map<String, Object?>> history,
    Map<String, Map<String, Object?>> rows,
    Set<String> selected,
    int previousLaunch,
  ) {
    var pool = candidates.where((pick) => !selected.contains(pick.id)).toList();
    if (pool.isEmpty) return null;

    final unseen = pool.where((pick) => !history.containsKey(pick.id)).toList();
    if (unseen.isNotEmpty) {
      pool = unseen;
    } else {
      // Once every eligible entry has appeared, a new cycle prefers songs not
      // shown on the immediately preceding launch, then the least-shown ones.
      final notPrevious = pool
          .where((pick) => history[pick.id]!['last_launch'] != previousLaunch)
          .toList();
      if (notPrevious.isNotEmpty) pool = notPrevious;
      final minCount = pool
          .map((pick) => history[pick.id]!['shown_count'] as int)
          .reduce(min);
      pool = pool
          .where((pick) => history[pick.id]!['shown_count'] == minCount)
          .toList();
    }

    int weight(DiscoveryPick pick) {
      final base = switch (pick.tier) {
        DiscoveryTier.popular => 8,
        DiscoveryTier.curated => 5,
        DiscoveryTier.discovery => 2,
      };
      final localAdds = rows[pick.id]!['queued_count'] as int;
      return base + min(localAdds, 3);
    }

    final total = pool.fold<int>(0, (sum, pick) => sum + weight(pick));
    var roll = _random.nextInt(total);
    for (final pick in pool) {
      roll -= weight(pick);
      if (roll < 0) return pick;
    }
    return pool.last;
  }

  @override
  Future<Map<String, List<SongbookEntry>>> recommendationsForLaunch() =>
      db.transaction((txn) async {
        final current = await txn.query(
          'discovery_launch',
          columns: ['sequence'],
          where: 'id = 1',
        );
        final previousLaunch = current.single['sequence'] as int;
        final historyRows = await txn.query('discovery_history');
        final history = {
          for (final row in historyRows) row['song_id'] as String: row,
        };
        final rows = await _rows(
          txn,
          discoveryCategories.expand(
            (category) => category.picks.map((pick) => pick.id),
          ),
        );
        final selected = <String>{};
        final pages = <String, List<SongbookEntry>>{};

        // The Pop & Rock pool overlaps three broader groups. Reserve its
        // narrow choices first, while keeping the public category order intact.
        final allocationOrder = [
          ...discoveryCategories.where((c) => c.name == 'Pop & Rock'),
          ...discoveryCategories.where(
            (c) => c.name != 'Pop & Rock' && !c.isDynamic,
          ),
        ];
        for (final category in allocationOrder) {
          final candidates = _eligible(category, rows);
          final picks = <DiscoveryPick>[];
          void take(List<DiscoveryPick> pool, int target) {
            while (picks.length < target) {
              final pick = _choose(
                pool,
                history,
                rows,
                selected,
                previousLaunch,
              );
              if (pick == null) break;
              selected.add(pick.id);
              picks.add(pick);
            }
          }

          take(
            candidates
                .where((pick) => pick.tier != DiscoveryTier.discovery)
                .toList(),
            4,
          );
          take(
            candidates
                .where((pick) => pick.tier == DiscoveryTier.discovery)
                .toList(),
            5,
          );
          take(candidates, 5);
          pages[category.name] = [
            for (final pick in picks) SongbookEntry.fromRow(rows[pick.id]!),
          ];
        }

        final nextLaunch = previousLaunch + 1;
        await txn.update('discovery_launch', {
          'sequence': nextLaunch,
        }, where: 'id = 1');
        for (final id in selected) {
          await txn.insert('discovery_history', {
            'song_id': id,
            'last_launch': 0,
            'shown_count': 0,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
          await txn.rawUpdate(
            '''
            UPDATE discovery_history
            SET last_launch = ?, shown_count = shown_count + 1
            WHERE song_id = ?
          ''',
            [nextLaunch, id],
          );
        }
        return pages;
      });

  Future<void> _increment(String songId, String field) async {
    if (field != 'selected_count' && field != 'queued_count') {
      throw ArgumentError.value(field);
    }
    await db.transaction((txn) async {
      await txn.insert('discovery_usage', {
        'song_id': songId,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      await txn.rawUpdate(
        'UPDATE discovery_usage SET $field = $field + 1 '
        'WHERE song_id = ?',
        [songId],
      );
    });
  }

  @override
  Future<void> recordSelection(String songId) =>
      _increment(songId, 'selected_count');
  @override
  Future<void> recordQueueAddition(String songId) =>
      _increment(songId, 'queued_count');
  @override
  Future<void> close() => songbook.close();
}
