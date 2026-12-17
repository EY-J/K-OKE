import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/songbook/discovery_classifications.dart';
import 'package:koke_mobile/songbook/recommendation_rotation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

List<RecommendationOption<int>> options(int count, {String prefix = 'song'}) =>
    [
      for (var index = 0; index < count; index++)
        RecommendationOption(
          value: index,
          id: '$prefix-$index',
          songKey: '$prefix title $index|artist',
          popularity: 4 - index / count * 3,
          relevance: index.isEven ? 1.5 : 1,
        ),
    ];

void main() {
  sqfliteFfiInit();

  test(
    'all eight categories get fresh launch selections from local pools',
    () async {
      final dir = await Directory.systemTemp.createTemp('koke-exposure-');
      final path = '${dir.path}${Platform.pathSeparator}history.db';
      addTearDown(() => dir.delete(recursive: true));
      final first = await RecommendationRotationStore.open(
        factory: databaseFactoryFfi,
        path: path,
        random: Random(4),
      );
      final prior = <String, Set<int>>{};
      for (final category in discoveryCategories) {
        final picks = first.select(
          category.name,
          options(14, prefix: category.name),
        );
        expect(picks, hasLength(5));
        prior[category.name] = picks.toSet();
      }
      await first.close();

      final second = await RecommendationRotationStore.open(
        factory: databaseFactoryFfi,
        path: path,
        random: Random(4),
      );
      for (final category in discoveryCategories) {
        final picks = second.select(
          category.name,
          options(14, prefix: category.name),
        );
        expect(picks, hasLength(5));
        expect(
          picks.toSet().intersection(prior[category.name]!),
          isEmpty,
          reason: category.name,
        );
      }
      await second.close();
    },
  );

  test(
    'reentry rotates without changing a captured visible selection',
    () async {
      final store = RecommendationRotationStore.memory(random: Random(2));
      final pool = options(10);
      final visible = store.select('OPM Favorites', pool);
      final next = store.select('OPM Favorites', pool);
      expect(visible, hasLength(5));
      expect(next, hasLength(5));
      expect(visible.toSet().intersection(next.toSet()), isEmpty);
      expect(visible, isNot(next));
    },
  );

  test('small exhausted pools can repeat and never invent rows', () async {
    final store = RecommendationRotationStore.memory(random: Random(8));
    final pool = options(3);
    expect(store.select('Trending Now', pool), hasLength(3));
    expect(store.select('Trending Now', pool), hasLength(3));
    expect(
      store.select('Trending Now', const <RecommendationOption<int>>[]),
      isEmpty,
    );
  });

  test('popularity and category relevance influence weighted order', () {
    var strongerFirst = 0;
    for (var seed = 0; seed < 100; seed++) {
      final store = RecommendationRotationStore.memory(random: Random(seed));
      final first = store.select('Duets', const [
        RecommendationOption(
          value: 'strong',
          id: 'a',
          songKey: 'strong|artist',
          popularity: 4,
          relevance: 2,
        ),
        RecommendationOption(
          value: 'weak',
          id: 'b',
          songKey: 'weak|artist',
          popularity: 1,
          relevance: 1,
        ),
      ]).first;
      if (first == 'strong') strongerFirst++;
    }
    expect(strongerFirst, greaterThan(65));
  });

  test('source alternation survives restart and unavailable sources', () async {
    final dir = await Directory.systemTemp.createTemp('koke-source-');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}${Platform.pathSeparator}history.db';
    final first = await RecommendationRotationStore.open(
      factory: databaseFactoryFfi,
      path: path,
    );
    expect(
      first.chooseSource(
        'Duets',
        onlineAvailable: true,
        songbookAvailable: true,
      ),
      RecommendationSource.online,
    );
    expect(
      first.chooseSource(
        'Duets',
        onlineAvailable: true,
        songbookAvailable: true,
      ),
      RecommendationSource.songbook,
    );
    expect(
      first.chooseSource(
        'Duets',
        onlineAvailable: false,
        songbookAvailable: true,
      ),
      RecommendationSource.songbook,
    );
    await first.close();
    final second = await RecommendationRotationStore.open(
      factory: databaseFactoryFfi,
      path: path,
    );
    expect(
      second.chooseSource(
        'Duets',
        onlineAvailable: true,
        songbookAvailable: true,
      ),
      RecommendationSource.online,
    );
    expect(
      second.chooseSource(
        'Duets',
        onlineAvailable: true,
        songbookAvailable: true,
      ),
      RecommendationSource.songbook,
    );
    await second.close();
  });

  test('online exposure identifiers expire while offline history stays', () async {
    final dir = await Directory.systemTemp.createTemp('koke-exposure-age-');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}${Platform.pathSeparator}history.db';
    final store = await RecommendationRotationStore.open(
      factory: databaseFactoryFfi, path: path);
    store.select('Duets', options(1, prefix: 'online'),
      recommendationSource: RecommendationSource.online);
    store.select('Duets', options(1, prefix: 'catalog'));
    await store.close();
    final db = await databaseFactoryFfi.openDatabase(path);
    await db.update('exposure', {'shown_at_ms': 1},
      where: "source = 'online'");
    await db.close();
    final reopened = await RecommendationRotationStore.open(
      factory: databaseFactoryFfi, path: path);
    await reopened.close();
    final inspect = await databaseFactoryFfi.openDatabase(path);
    final rows = await inspect.query('exposure');
    expect(rows, hasLength(1));
    expect(rows.single['source'], 'songbook');
    await inspect.close();
  });

  test('legacy untimed exposure identifiers are removed on upgrade', () async {
    final dir = await Directory.systemTemp.createTemp('koke-exposure-v2-');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}${Platform.pathSeparator}history.db';
    final old = await databaseFactoryFfi.openDatabase(path,
      options: OpenDatabaseOptions(version: 2, onCreate: (db, _) async {
        await db.execute('CREATE TABLE exposure_meta (id INTEGER PRIMARY KEY, '
          'launch INTEGER NOT NULL, sequence INTEGER NOT NULL)');
        await db.insert('exposure_meta', {'id': 1, 'launch': 1, 'sequence': 1});
        await db.execute('CREATE TABLE category_source (category TEXT PRIMARY KEY, '
          'next_source TEXT NOT NULL)');
        await db.execute('CREATE TABLE exposure (category TEXT NOT NULL, '
          'item_id TEXT NOT NULL, song_key TEXT NOT NULL, shown_count INTEGER NOT NULL, '
          'last_launch INTEGER NOT NULL, last_sequence INTEGER NOT NULL, '
          'PRIMARY KEY(category, item_id))');
        await db.insert('exposure', {'category': 'Duets', 'item_id': 'aS2mCY0o12k',
          'song_key': 'old title|old artist', 'shown_count': 1,
          'last_launch': 1, 'last_sequence': 1});
      }));
    await old.close();
    final store = await RecommendationRotationStore.open(
      factory: databaseFactoryFfi, path: path);
    await store.close();
    final inspect = await databaseFactoryFfi.openDatabase(path);
    expect(await inspect.query('exposure'), isEmpty);
    await inspect.close();
  });
}
