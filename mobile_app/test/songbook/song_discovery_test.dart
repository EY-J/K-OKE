import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/catalog/migration_001.dart'
    show catalogSchemaVersion;
import 'package:koke_mobile/songbook/song_discovery.dart';
import 'package:koke_mobile/songbook/songbook_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test(
    'all categories use real distinct source rows and reviewed evidence',
    () async {
      final asset = await File(songbookAssetPath).readAsString();
      final repo = DiscoveryRepository(
        await SongbookRepository.open(
          factory: databaseFactoryFfi,
          path: inMemoryDatabasePath,
          loadAsset: () async => asset,
        ),
        random: Random(1),
      );
      addTearDown(repo.close);
      expect(discoveryCategories, hasLength(8));
      expect(discoveryCategories.first.name, 'Trending Now');
      expect(discoveryCategories.first.isDynamic, isTrue);
      expect(discoveryCategories.skip(1).map((category) => category.name), [
        'OPM Favorites',
        'International Hits',
        'Love Songs',
        'Duets',
        '80s & 90s Classics',
        'Pop & Rock',
        'Christmas Favorites',
      ]);
      expect(
        (await repo.db.rawQuery('PRAGMA user_version')).single['user_version'],
        catalogSchemaVersion,
      );
      for (final category in discoveryCategories) {
        if (category.isDynamic) continue;
        expect(
          category.picks.length,
          greaterThanOrEqualTo(6),
          reason: category.name,
        );
        expect(
          category.picks.map((pick) => pick.id).toSet(),
          hasLength(category.picks.length),
        );
        expect(
          category.picks.every((pick) => pick.evidence.isNotEmpty),
          isTrue,
        );
        final found = await repo.featured(category);
        expect(
          found.length,
          greaterThanOrEqualTo(category.picks.length),
          reason: category.name,
        );
        expect(
          found.every(
            (entry) =>
                entry.title.isNotEmpty && entry.originalNumber.isNotEmpty,
          ),
          isTrue,
        );
        if (category.sourceCategory != null) {
          expect(
            found.every((entry) => entry.category == category.sourceCategory),
            isTrue,
          );
        }
      }
      final sameTitleDifferentArtists = await repo.featured(
        const DiscoveryCategory(
          'Halik review check',
          'Source rows only',
          'Needs review',
          [
            DiscoveryPick(
              '4e5fa417f5525485d81b6186',
              DiscoveryTier.curated,
              'catalog',
            ),
            DiscoveryPick(
              'f41138d69c781dc747ed794d',
              DiscoveryTier.curated,
              'catalog',
            ),
          ],
        ),
      );
      expect(sameTitleDifferentArtists.map((e) => e.artist).toSet(), {
        'Kamikazee',
        'Aegis',
      });
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test('fresh launches vary, avoid repeats and persist anonymous history', () async {
    final temp = await Directory.systemTemp.createTemp('koke-discovery-');
    final path = '${temp.path}${Platform.pathSeparator}catalog.db';
    final asset = await File(songbookAssetPath).readAsString();
    Future<DiscoveryRepository> open(int seed) async => DiscoveryRepository(
      await SongbookRepository.open(
        factory: databaseFactoryFfi,
        path: path,
        loadAsset: () async => asset,
      ),
      random: Random(seed),
    );
    var repo = await open(1);
    addTearDown(() async {
      if (repo.db.isOpen) await repo.close();
      await temp.delete(recursive: true);
    });
    final first = await repo.recommendationsForLaunch();
    expect(first, hasLength(7));
    final firstIds = first.values
        .expand((entries) => entries.map((e) => e.id))
        .toSet();
    expect(firstIds, hasLength(35));
    for (final category in discoveryCategories) {
      if (category.isDynamic) continue;
      final entries = first[category.name]!;
      expect(entries, hasLength(5), reason: category.name);
      final tiers = entries
          .map(
            (entry) =>
                category.picks.singleWhere((pick) => pick.id == entry.id).tier,
          )
          .toList();
      expect(
        tiers.where((tier) => tier != DiscoveryTier.discovery),
        hasLength(4),
        reason: category.name,
      );
      expect(
        tiers.where((tier) => tier == DiscoveryTier.discovery),
        hasLength(1),
      );
    }
    final selectedId = first.values.first.first.id;
    await repo.recordSelection(selectedId);
    await repo.recordQueueAddition(selectedId);
    expect(
      (await repo.db.query(
        'discovery_usage',
        where: 'song_id = ?',
        whereArgs: [selectedId],
      )).single['queued_count'],
      1,
    );
    await repo.close();

    repo = await open(2);
    final second = await repo.recommendationsForLaunch();
    final secondIds = second.values
        .expand((entries) => entries.map((e) => e.id))
        .toSet();
    expect(secondIds, hasLength(35));
    expect(secondIds, isNot(firstIds));
    for (final categoryName in [
      'Love Songs',
      'Christmas Favorites',
      'OPM Favorites',
    ]) {
      final previous = first[categoryName]!.map((song) => song.id).toSet();
      final current = second[categoryName]!.map((song) => song.id).toSet();
      expect(
        current.difference(previous).length,
        greaterThanOrEqualTo(2),
        reason: categoryName,
      );
    }
    expect((await repo.db.query('discovery_launch')).single['sequence'], 2);
    expect(
      (await repo.db.query(
        'discovery_usage',
        where: 'song_id = ?',
        whereArgs: [selectedId],
      )).single['selected_count'],
      1,
    );
    await repo.close();

    // Exhaust the small reviewed pools; a cycle then resumes without duplicates
    // inside any launch and avoids the immediately previous launch if possible.
    for (var launch = 3; launch <= 6; launch++) {
      repo = await open(launch);
      final page = await repo.recommendationsForLaunch();
      final ids = page.values
          .expand((entries) => entries.map((e) => e.id))
          .toList();
      expect(ids.toSet(), hasLength(ids.length));
      expect(page.values.every((entries) => entries.length >= 3), isTrue);
      await repo.close();
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
