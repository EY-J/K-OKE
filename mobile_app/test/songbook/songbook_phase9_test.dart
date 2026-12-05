import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/catalog/karaoke_query_expansion.dart';
import 'package:koke_mobile/songbook/songbook_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test(
    'complete PDF import preserves every reference and browses all categories',
    () async {
      final asset = await File('assets/songbook/platinum-p59-v2.json')
          .readAsString();
      final source = jsonDecode(asset) as Map<String, dynamic>;
      final repository = await SongbookRepository.open(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
        loadAsset: () async => asset,
      );
      addTearDown(repository.close);
      final db = repository.db;
      expect(
        (await db.rawQuery('PRAGMA user_version')).single['user_version'],
        13,
      );
      expect(
        (await db.rawQuery('SELECT count(*) n FROM songbook_song')).single['n'],
        source['unique_count'],
      );
      expect(
        (await db.rawQuery('SELECT count(*) n FROM songbook_reference'))
            .single['n'],
        7646,
      );
      expect(
        (await db.rawQuery(
          'SELECT count(DISTINCT source_page) n FROM songbook_reference',
        )).single['n'],
        78,
      );
      expect((await db.rawQuery('PRAGMA foreign_key_check')), isEmpty);
      expect(
        (await db.query('song', where: 'song_number = 1')).single['title'],
        'Totoy Bibo',
      );
      for (final category in songbookCategories.skip(1)) {
        final count = (await db.rawQuery(
          'SELECT count(*) n FROM songbook_song WHERE category = ?',
          [category],
        )).single['n'];
        expect(count, (source['counts'] as Map<String, dynamic>)[category]);
        expect((await repository.browse(category: category)), isNotEmpty);
      }
      final opm = await repository.browse(category: 'OPM', query: '3057');
      expect(opm.single.title, 'Ang Huling El Bimbo');
      expect(opm.single.artist, 'Eraser Heads');
      expect(opm.single.sourcePage, 4);
      expect(
        karaokeDiscoveryQueries(songbookKaraokeSearchText(opm.single)).first,
        'Ang Huling El Bimbo Eraserheads Karaoke',
      );
      expect(
        (await repository.browse(
          category: 'International',
          query: '0079',
        )).single.title,
        'Zombie',
      );
      expect(
        (await repository.browse(category: 'All', query: '44315')).single.title,
        'Zombie',
      );
      expect(
        (await repository.browse(
          category: 'All',
          query: '44017',
        )).single.sourceNumbers,
        containsAll(['4296', '44017']),
      );
      expect(
        (await repository.browse(category: 'All', query: '44384')),
        hasLength(2),
      );
      expect(
        (await repository.browse(category: 'All', query: 'Visayan Song')),
        isNotEmpty,
      );
      expect(
        (await repository.browse(category: 'All', letter: 'A')),
        isNotEmpty,
      );
      expect(
        (await repository.browse(category: 'All')),
        hasLength(songbookPageSize),
      );
      expect(
        (await repository.browse(category: 'All', page: 1)),
        hasLength(songbookPageSize),
      );
      await repository.importAsset(asset);
      expect(
        (await db.rawQuery('SELECT count(*) n FROM songbook_reference'))
            .single['n'],
        7646,
      );
      await expectLater(
        repository.importAsset('{"catalog_version":"bad"}'),
        throwsFormatException,
      );
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test('v10 source rows remain intact after the v11 complete import', () async {
    final directory = await Directory.systemTemp.createTemp(
      'koke-songbook-upgrade-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}${Platform.pathSeparator}catalog.db';
    final legacy = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 10,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE songbook_import (source_volume TEXT PRIMARY KEY, catalog_version TEXT, imported_at_ms INTEGER, row_count INTEGER)',
          );
          await db.execute(
            'CREATE TABLE songbook_entry (id TEXT PRIMARY KEY, original_number TEXT)',
          );
          await db.insert('songbook_entry', {
            'id': 'legacy-row',
            'original_number': '0079',
          });
          await db.insert('songbook_import', {
            'source_volume': 'Platinum Karaoke P-Series Volume 59',
            'catalog_version': 'platinum-p59-v1',
            'imported_at_ms': 1,
            'row_count': 1,
          });
        },
      ),
    );
    await legacy.close();
    final asset = await File('assets/songbook/platinum-p59-v2.json')
        .readAsString();
    final repository = await SongbookRepository.open(
      factory: databaseFactoryFfi,
      path: path,
      loadAsset: () async => asset,
    );
    addTearDown(repository.close);
    expect(
      (await repository.db.query(
        'songbook_entry',
        where: 'id = ?',
        whereArgs: ['legacy-row'],
      )),
      hasLength(1),
    );
    expect(
      (await repository.db.rawQuery('SELECT count(*) n FROM songbook_song'))
          .single['n'],
      7637,
    );
    expect(
      (await repository.db.rawQuery('PRAGMA user_version'))
          .single['user_version'],
      13,
    );
  }, timeout: const Timeout(Duration(minutes: 2)));
}
