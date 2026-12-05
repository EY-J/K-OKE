import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/catalog/catalog_database.dart';
import 'package:koke_mobile/catalog/catalog_repository.dart';
import 'package:koke_mobile/catalog/migration_001.dart';
import 'package:koke_mobile/catalog/migration_002.dart';
import 'package:koke_mobile/catalog/migration_003.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test(
    'replacement is public while failed embed remains unavailable',
    () async {
      final db = await openCatalogDatabase(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      addTearDown(db.close);
      expect(
        (await db.rawQuery('PRAGMA user_version')).single['user_version'],
        13,
      );
      final repository = CatalogRepository(db);
      final public = await repository.searchApproved(
        'Totoy Bibo',
        now: DateTime.utc(2026, 11, 18, 14, 8),
      );
      expect(public, hasLength(1));
      expect(public.single.videoId, 'zF0fItihuAo');
      expect(public.single.songNumber, 1);
      final song = (await db.query('song', where: 'song_number = 1')).single;
      expect(song['song_number'], 1);
      expect(song['id'], 'totoy-bibo-vhong-navarro');
      expect(song['title'], 'Totoy Bibo');
      expect(song['artist'], 'Vhong Navarro');
      final videos = await db.query('karaoke_video', orderBy: 'video_id');
      expect(videos, hasLength(5));
      final global = videos.singleWhere(
        (row) => row['video_id'] == 'ki6GPleDNPg',
      );
      expect(global['verification_status'], 'approved');
      expect(global['available'], 0);
      expect(
        videos.singleWhere(
          (row) => row['video_id'] == 'zF0fItihuAo',
        )['available'],
        1,
      );
      expect(
        videos.singleWhere(
          (row) => row['video_id'] == 'gKQSNuRQZJ0',
        )['available'],
        1,
      );
      expect(
        videos.singleWhere(
          (row) => row['video_id'] == 'aS2mCYOo12k',
        )['available'],
        0,
      );
      expect(
        videos.singleWhere(
          (row) => row['video_id'] == 'aS2mCY0o12k',
        )['available'],
        1,
      );
      expect(
        (await repository.searchApproved(
          'Totoy',
          categoryCode: 'opm',
          now: DateTime.utc(2026, 11, 18, 14, 8),
        )),
        hasLength(1),
      );
      expect(await repository.verificationHistory('ki6GPleDNPg'), hasLength(1));
      expect(
        (await db.query(
          'discovery_candidate',
          where: 'video_id = ?',
          whereArgs: ['zF0fItihuAo'],
        )).single['review_state'],
        'approved',
      );
      expect(
        (await db.query(
          'discovery_candidate',
          where: 'video_id = ?',
          whereArgs: ['ki6GPleDNPg'],
        )).single['review_state'],
        'approved',
      );
      expect(
        (await repository.approvedForVideoIds(
          ['ki6GPleDNPg', 'zF0fItihuAo'],
          now: DateTime.utc(2026, 11, 18, 14, 8),
        )).map((entry) => entry.videoId),
        ['zF0fItihuAo'],
      );
      expect(await repository.verificationHistory('zF0fItihuAo'), hasLength(1));
    },
  );

  test('version 1 upgrade preserves an existing private candidate', () async {
    final directory = await Directory.systemTemp.createTemp('koke-pilot-v6-');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}${Platform.pathSeparator}catalog.db';
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) => migrateCatalogToV1(db),
      ),
    );
    await old.insert('discovery_candidate', {
      'video_id': 'zF0fItihuAo',
      'original_title': 'Previously observed Harana title',
      'description': 'Audio pending',
      'channel_title': 'Harana Karaoke',
      'discovered_at_ms': DateTime.utc(2026, 11, 18).millisecondsSinceEpoch,
      'review_state': 'pending',
    });
    await old.close();

    final upgraded = await openCatalogDatabase(
      factory: databaseFactoryFfi,
      path: path,
    );
    addTearDown(upgraded.close);
    expect(
      (await upgraded.rawQuery('PRAGMA user_version')).single['user_version'],
      13,
    );
    expect(
      (await upgraded.query(
        'song',
        where: 'song_number = 1',
      )).single['song_number'],
      1,
    );
    final harana = (await upgraded.query(
      'discovery_candidate',
      where: 'video_id = ?',
      whereArgs: ['zF0fItihuAo'],
    )).single;
    expect(harana['original_title'], 'Previously observed Harana title');
    expect(harana['review_state'], 'approved');
    expect(await upgraded.query('verification_event'), hasLength(5));
    expect(await upgraded.query('karaoke_video'), hasLength(5));
    final videos = await upgraded.query('karaoke_video', orderBy: 'video_id');
    expect(
      videos.singleWhere(
        (row) => row['video_id'] == 'ki6GPleDNPg',
      )['available'],
      0,
    );
    expect(
      videos.singleWhere(
        (row) => row['video_id'] == 'zF0fItihuAo',
      )['available'],
      1,
    );
    expect(
      videos.singleWhere(
        (row) => row['video_id'] == 'zF0fItihuAo',
      )['original_title'],
      'Previously observed Harana title',
    );
  });

  test('installed version 3 upgrades without changing song number', () async {
    final directory = await Directory.systemTemp.createTemp('koke-pilot-v3-');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}${Platform.pathSeparator}catalog.db';
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 3,
        onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) async {
          await migrateCatalogToV1(db);
          await migrateCatalogToV2(db);
          await migrateCatalogToV3(db);
        },
      ),
    );
    expect((await old.query('karaoke_video')).single['available'], 0);
    await old.close();

    final upgraded = await openCatalogDatabase(
      factory: databaseFactoryFfi,
      path: path,
    );
    addTearDown(upgraded.close);
    expect(
      (await upgraded.rawQuery('PRAGMA user_version')).single['user_version'],
      13,
    );
    expect(
      (await upgraded.query(
        'song',
        where: 'song_number = 1',
      )).single['song_number'],
      1,
    );
    final videos = await upgraded.query('karaoke_video', orderBy: 'video_id');
    expect(videos, hasLength(5));
    expect(
      videos.singleWhere(
        (row) => row['video_id'] == 'ki6GPleDNPg',
      )['available'],
      0,
    );
    expect(
      videos.singleWhere(
        (row) => row['video_id'] == 'zF0fItihuAo',
      )['available'],
      1,
    );
    expect(await upgraded.query('verification_event'), hasLength(5));
  });
}
