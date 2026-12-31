import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/catalog/karaoke_query_expansion.dart';
import 'package:koke_mobile/catalog/migration_001.dart';
import 'package:koke_mobile/catalog/migration_002.dart';
import 'package:koke_mobile/catalog/migration_003.dart';
import 'package:koke_mobile/catalog/migration_004.dart';
import 'package:koke_mobile/catalog/migration_005.dart';
import 'package:koke_mobile/catalog/migration_006.dart';
import 'package:koke_mobile/catalog/migration_007.dart';
import 'package:koke_mobile/catalog/migration_008.dart';
import 'package:koke_mobile/catalog/migration_009.dart';
import 'package:koke_mobile/catalog/migration_010.dart';
import 'package:koke_mobile/songbook/songbook_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  test('retry reloads the live asset after an initial bundle miss', () async {
    final asset = await File(songbookAssetPath).readAsBytes();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var attempts = 0;
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      final path = utf8.decode(Uint8List.sublistView(message!));
      if (path != songbookAssetPath) return null;
      if (++attempts == 1) return null;
      return ByteData.sublistView(asset);
    });
    addTearDown(() {
      messenger.setMockMessageHandler('flutter/assets', null);
      rootBundle.evict(songbookAssetPath);
    });
    Future<SongbookRepository> open() => SongbookRepository.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    await expectLater(open(), throwsA(isA<FlutterError>()));
    final repository = await open();
    addTearDown(repository.close);
    expect(attempts, 2);
    expect(
      (await repository.browse(category: 'OPM', query: '100014')).single.title,
      'Multo',
    );
  });

  test(
    'expanded catalog preserves every reference and browses all categories',
    () async {
      final asset = await File(songbookAssetPath).readAsString();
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
        catalogSchemaVersion,
      );
      expect(
        (await db.rawQuery('SELECT count(*) n FROM songbook_song')).single['n'],
        source['unique_count'],
      );
      expect(
        (await db.rawQuery('SELECT count(*) n FROM songbook_reference'))
            .single['n'],
        source['raw_count'],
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
      // The same repository queries serve the three visible tabs. Verify
      // their complete paginated results against the active asset.
      for (final category in ['All', 'OPM', 'International']) {
        final expectedIds = (source['entries'] as List)
            .where((row) {
              if (category == 'All') return true;
              if (category == 'OPM') {
                return ['OPM', 'Visayan', 'Ilocano'].contains(row['category']);
              }
              return row['category'] == category;
            })
            .map((row) => row['id'] as String)
            .toSet();
        final browsedIds = <String>{};
        for (var page = 0; ; page++) {
          final rows = await repository.browse(category: category, page: page);
          for (final row in rows) {
            expect(
              browsedIds.add(row.id),
              isTrue,
              reason: '$category page $page',
            );
          }
          if (rows.length < songbookPageSize) break;
        }
        expect(browsedIds, expectedIds, reason: category);
      }
      for (final (number, title, category) in [
        ('8809', 'Adik Daw', 'Visayan'),
        ('8632', 'Agayat Ken Paayat', 'Ilocano'),
      ]) {
        final match = await repository.browse(
          category: 'OPM',
          query: number,
          letter: 'A',
        );
        expect((match.single.title, match.single.category), (title, category));
        expect(
          await repository.browse(category: 'International', query: number),
          isEmpty,
        );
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
      final newOpm = (await repository.browse(
        category: 'OPM',
        query: '17225',
      )).single;
      expect(newOpm.title, 'A New Tattoo');
      expect(newOpm.artist, 'Urbandub');
      expect(songbookKaraokeSearchText(newOpm), 'A New Tattoo Urbandub');
      expect(
        (await repository.browse(
          category: 'All',
          query: 'a new tattoo',
        )).map((song) => song.id),
        contains(newOpm.id),
      );
      expect(
        (await repository.browse(
          category: 'OPM',
          letter: 'A',
          query: 'urbandub',
        )).map((song) => song.id),
        contains(newOpm.id),
      );
      expect(
        await repository.browse(
          category: 'OPM',
          letter: 'Z',
          query: 'urbandub',
        ),
        isEmpty,
      );
      final newInternational = (await repository.browse(
        category: 'International',
        query: '16238',
      )).single;
      expect(newInternational.title, 'Thinking Out Loud');
      expect(newInternational.artist, 'Ed Sheeran');
      expect(
        (await db.query(
          'songbook_song',
          where: 'id = ?',
          whereArgs: [newInternational.id],
        )).single['source_volume'],
        'Platinum Karaoke P-Series Volume 67',
      );
      expect(await repository.browse(category: 'OPM', query: '16238'), isEmpty);
      expect(await repository.browse(category: 'All', query: '17347'), isEmpty);
      for (final (title, artist, number) in [
        ('Dilaw', 'Maki', '100005'),
        ('MAPA', 'SB19', '100012'),
        ('Multo', 'Cup of Joe', '100014'),
        ('Palagi', 'TJ Monterde', '100015'),
        ('Pantropiko', 'BINI', '100017'),
        ('Raining in Manila', 'Lola Amour', '100021'),
      ]) {
        final entry = (await repository.browse(
          category: 'All',
          query: number,
        )).single;
        expect(
          (entry.title, entry.artist, entry.category),
          (title, artist, 'OPM'),
        );
        expect(
          (await repository.browse(
            category: 'OPM',
            query: '$title $artist',
          )).map((song) => song.id),
          contains(entry.id),
        );
        expect(
          await repository.browse(category: 'International', query: number),
          isEmpty,
        );
      }
      expect(
        (await repository.browse(
          category: 'International',
          query: '뱅뱅뱅',
        )).map((song) => song.title),
        contains('Bang Bang Bang (뱅뱅뱅)'),
      );
      expect(
        (await repository.browse(
          category: 'OPM',
          query: 'Iñigo Pascual',
        )).map((song) => song.title),
        contains("Dahil sa'yo"),
      );
      expect(
        (await repository.browse(
          category: 'All',
          query: '100079',
        )).single.originalNumber,
        '100079',
      );
      final newIds = await db.query(
        'songbook_song',
        columns: ['id', 'original_number'],
        where: 'length(original_number) = 6',
        orderBy: 'original_number',
      );
      final nextNumber = source['next_koke_number'] as int;
      expect(newIds, hasLength(nextNumber - 100000));
      expect(newIds.first['original_number'], '100000');
      expect(newIds[8308]['original_number'], '108308');
      expect(newIds.last['original_number'], (nextNumber - 1).toString());
      await repository.importAsset(asset);
      expect(
        (await db.rawQuery('SELECT count(*) n FROM songbook_reference'))
            .single['n'],
        source['raw_count'],
      );
      await expectLater(
        repository.importAsset('{"catalog_version":"bad"}'),
        throwsFormatException,
      );
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  for (final baselineVersion in ['v5', 'v6']) {
    test('$baselineVersion upgrades to v7 in place and preserves saved data', () async {
      final directory = await Directory.systemTemp.createTemp(
        'koke-songbook-$baselineVersion-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final path = '${directory.path}${Platform.pathSeparator}catalog.db';
      final asset = await File(songbookAssetPath).readAsString();
      Future<SongbookRepository> open() => SongbookRepository.open(
        factory: databaseFactoryFfi,
        path: path,
        loadAsset: () async => asset,
      );

      final baseline = jsonDecode(
        await File('assets/songbook/koke-songbook-$baselineVersion.json')
            .readAsString(),
      ) as Map<String, dynamic>;
      final v7 = jsonDecode(asset) as Map<String, dynamic>;
      final previous = await open();
      final db = previous.db;
      // Seed the earlier installation by removing only the v7 additions.
      await db.delete(
        'songbook_song',
        where: 'source_volume = ?',
        whereArgs: ['K-OKE Karaoke Extended 02A'],
      );
      const volume = 'Platinum Karaoke P-Series Volume 59';
      final oldEntries = baseline['entries'] as List;
      final newEntries = v7['entries'] as List;
      final rollbackFixture = db.batch();
      final changedIds = <String>{};
      for (var index = 0; index < oldEntries.length; index++) {
        final old = oldEntries[index] as Map<String, dynamic>;
        final current = newEntries[index] as Map<String, dynamic>;
        if (old['category'] == current['category']) continue;
        changedIds.add(old['id'] as String);
        rollbackFixture.update(
          'songbook_song',
          {
            'category': old['category'],
            'classification_reason': old['classification_reason'],
          },
          where: 'id = ?',
          whereArgs: [old['id']],
        );
      }
      expect(changedIds, baselineVersion == 'v5' ? isNotEmpty : isEmpty);
      await rollbackFixture.commit(noResult: true);
      await db.update(
        'songbook_import',
        {
          'catalog_version': 'koke-songbook-$baselineVersion',
          'row_count': baseline['raw_count'],
        },
        where: 'source_volume = ?',
        whereArgs: [volume],
      );
      final priorRows = await db.query('songbook_song', orderBy: 'id');
      final priorReferences = await db.query(
        'songbook_reference',
        orderBy: 'id',
      );
      expect(priorRows, hasLength(baseline['unique_count'] as int));
      expect(priorReferences, hasLength(baseline['raw_count'] as int));
      Map<String, dynamic>? classificationExample;
      if (changedIds.isNotEmpty) {
        classificationExample = newEntries.firstWhere(
          (row) => changedIds.contains(row['id']) && row['category'] == 'OPM',
        ) as Map<String, dynamic>;
        final priorClassification = (await db.query(
          'songbook_song',
          columns: ['category'],
          where: 'id = ?',
          whereArgs: [classificationExample['id']],
        )).single;
        expect(priorClassification['category'], 'Needs review');
      }
      final oldSong = (await previous.browse(
        category: 'All',
        query: '0079',
      )).single;

      final savedRows = <String, Map<String, Object?>>{
        'discovery_usage': {'song_id': oldSong.id, 'selected_count': 2},
        'discovery_history': {
          'song_id': oldSong.id,
          'last_launch': 3,
          'shown_count': 1,
        },
        'library_favorite': {
          'song_key': 'yt:abcdefghijk',
          'video_id': 'abcdefghijk',
          'source_id': '',
          'title': 'Saved song',
          'queue_title': 'Saved song',
          'artist': 'Singer',
          'channel': '',
          'thumbnail_url': '',
          'duration_ms': 0,
          'added_at_ms': 42,
        },
        'library_history_cache': {
          'tv_id': 'fixture-tv',
          'session_id': 'fixture-session',
          'playback_id': 'fixture-playback',
          'video_id': 'abcdefghijk',
          'title': 'Played song',
          'artist': 'Singer',
          'channel': '',
          'played_at_ms': 43,
          'duration_ms': 0,
        },
        'review_decision_archive': {
          'id': 'fixture-review',
          'source_event_id': 123,
          'decision': 'rejected',
          'reviewer': 'fixture',
          'reviewed_at_ms': 44,
          'karaoke_content_confirmed': 0,
          'picture_confirmed': 0,
          'audio_confirmed': 0,
          'embedding_confirmed': 0,
        },
      };
      final expected = <String, List<Map<String, Object?>>>{};
      for (final entry in savedRows.entries) {
        await db.insert(entry.key, entry.value);
        expected[entry.key] = await db.query(entry.key);
      }
      await previous.close();

      final upgradeWatch = Stopwatch()..start();
      final upgraded = await open();
      upgradeWatch.stop();
      stdout.writeln(
        'SONGBOOK_UPGRADE $baselineVersion ms=${upgradeWatch.elapsedMilliseconds}',
      );
      addTearDown(upgraded.close);
      final current = upgraded.db;
      expect(
        (await upgraded.browse(category: 'All', query: '0079')).single.id,
        oldSong.id,
      );
      expect(
        (await upgraded.browse(
          category: 'International',
          query: '16238',
        )).single.title,
        'Thinking Out Loud',
      );
      for (final entry in expected.entries) {
        expect(await current.query(entry.key), entry.value);
      }
      final import = (await current.query(
        'songbook_import',
        where: 'source_volume = ?',
        whereArgs: [volume],
      )).single;
      expect(import['catalog_version'], 'koke-songbook-v7');
      expect(import['row_count'], v7['raw_count']);
      final nextById = {for (final row in newEntries) row['id']: row};
      final expectedRows = priorRows.map((row) {
        final id = row['id'];
        if (!changedIds.contains(id)) return row;
        final expected = nextById[id];
        return {
          ...row,
          'category': expected['category'],
          'classification_reason': expected['classification_reason'],
        };
      }).toList();
      final songs = await current.query('songbook_song', orderBy: 'id');
      final oldIds = {for (final row in priorRows) row['id']};
      expect(songs.where((row) => oldIds.contains(row['id'])), expectedRows);
      final references = await current.query(
        'songbook_reference',
        orderBy: 'id',
      );
      final oldRefIds = {for (final row in priorReferences) row['id']};
      expect(
        references.where((row) => oldRefIds.contains(row['id'])),
        priorReferences,
      );
      expect(songs, hasLength(v7['unique_count'] as int));
      expect(references, hasLength(v7['raw_count'] as int));
      if (classificationExample != null) {
        expect(
          (await upgraded.browse(
            category: 'OPM',
            query: classificationExample['original_number'] as String,
          )).map((song) => song.id),
          contains(classificationExample['id']),
        );
      }
      final firstNew = newEntries[oldEntries.length] as Map<String, dynamic>;
      final found = await upgraded.browse(
        category: firstNew['category'] as String,
        query: firstNew['original_number'] as String,
      );
      expect(
        (found.single.id, found.single.title, found.single.artist),
        (firstNew['id'], firstNew['title'], firstNew['artist']),
      );
      for (final query in [
        firstNew['title'] as String,
        firstNew['artist'] as String,
      ]) {
        expect(
          (await upgraded.browse(
            category: 'All',
            query: query,
          )).map((song) => song.id),
          contains(firstNew['id']),
        );
      }
      for (final (category, query, artist) in [
        ('OPM', 'Kahit Ayaw Mo Na', 'This Band'),
        ('International', 'Lovely Day', 'Bill Withers'),
        ('OPM', '17409', 'Indephums'),
      ]) {
        expect(
          (await upgraded.browse(
            category: category,
            query: query,
          )).map((song) => song.artist),
          contains(artist),
        );
      }
      await upgraded.importAsset(asset);
      expect(
        (await current.query(
          'songbook_import',
          where: 'source_volume = ?',
          whereArgs: [volume],
        )).single,
        import,
      );
      expect((await current.rawQuery('PRAGMA foreign_key_check')), isEmpty);
      expect(
        (await current.rawQuery('PRAGMA integrity_check')).single.values.single,
        'ok',
      );
    }, timeout: const Timeout(Duration(minutes: 2)));
  }

  test('v10 source rows remain intact after the expanded import', () async {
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
          await migrateCatalogToV1(db);
          await migrateCatalogToV2(db);
          await migrateCatalogToV3(db);
          await migrateCatalogToV4(db);
          await migrateCatalogToV5(db);
          await migrateCatalogToV6(db);
          await migrateCatalogToV7(db);
          await migrateCatalogToV8(db);
          await migrateCatalogToV9(db);
          await migrateCatalogToV10(db);
          await db.insert('songbook_entry', {
            'id': 'legacy-row',
            'source_volume': 'Platinum Karaoke P-Series Volume 59',
            'source_page': 1,
            'source_column': 1,
            'original_number': '0079',
            'title': 'Zombie',
            'artist': 'The Cranberries',
            'category': 'International',
            'classification_status': 'included',
            'classification_reason': 'Fixture',
            'search_title': 'zombie',
            'search_artist': 'the cranberries',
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
    final asset = await File(songbookAssetPath).readAsString();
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
      (jsonDecode(asset) as Map<String, dynamic>)['unique_count'],
    );
    expect(
      (await repository.db.rawQuery('PRAGMA user_version'))
          .single['user_version'],
      catalogSchemaVersion,
    );
  }, timeout: const Timeout(Duration(minutes: 2)));
}
