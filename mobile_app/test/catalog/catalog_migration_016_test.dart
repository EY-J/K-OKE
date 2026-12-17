import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/catalog/catalog_database.dart';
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
import 'package:koke_mobile/catalog/migration_011.dart';
import 'package:koke_mobile/catalog/migration_012.dart';
import 'package:koke_mobile/catalog/migration_013.dart';
import 'package:koke_mobile/catalog/migration_014.dart';
import 'package:koke_mobile/catalog/migration_015.dart';
import 'package:koke_mobile/catalog/migration_016.dart';
import 'package:koke_mobile/catalog/review_metadata_lifecycle.dart';
import 'package:koke_mobile/my_library.dart';
import 'package:koke_mobile/songbook/youtube_search_api.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  const id = 'zF0fItihuAo';
  final now = DateTime.utc(2026, 12, 9);

  Future<Database> open() => openCatalogDatabase(
    factory: databaseFactoryFfi, path: inMemoryDatabasePath);

  test('V15 favorite upgrade keeps selection and timestamp with internal key', () async {
    final directory = await Directory.systemTemp.createTemp('koke-v15-upgrade-');
    final path = '${directory.path}${Platform.pathSeparator}catalog.db';
    try {
      final old = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(version: 15,
          onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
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
            await migrateCatalogToV11(db);
            await migrateCatalogToV12(db);
            await migrateCatalogToV13(db);
            await migrateCatalogToV14(db);
            await migrateCatalogToV15(db);
          }));
      await old.insert('library_favorite', {
        'song_key': 'video:$id', 'video_id': id, 'source_id': id,
        'title': 'Favorite song', 'queue_title': 'Video title',
        'artist': 'Artist', 'channel': 'Channel', 'thumbnail_url': '',
        'duration_ms': 0, 'added_at_ms': 123456,
      });
      await old.close();
      final upgraded = await openCatalogDatabase(
        factory: databaseFactoryFfi, path: path);
      final favorite = (await MyLibraryStore(upgraded).favorites()).single;
      expect(favorite.key, startsWith('favorite:'));
      expect(favorite.videoId, id);
      expect(favorite.addedAtMs, 123456);
      expect(await upgraded.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      await upgraded.close();
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test('legacy reviews become immutable ID-free audit records', () async {
    final db = await open();
    addTearDown(db.close);
    final source = await db.query('verification_event');
    final audit = await db.query('review_decision_archive');
    expect(audit.length, source.length);
    expect(audit.map((row) => row['source_event_id']).toSet(),
      source.map((row) => row['id']).toSet());
    final columns = (await db.rawQuery('PRAGMA table_info(review_decision_archive)'))
      .map((row) => row['name']).toSet();
    expect(columns, isNot(contains('video_id')));
    expect(columns, isNot(contains('notes')));
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    expect((await db.query('review_association')).every(
      (row) => row['fetched_at_ms'] == 0), isTrue);
    expect((await db.query('karaoke_video')).every(
      (row) => row['original_title'] == null && row['available'] == 0), isTrue);
  });

  test('failed upgrade rolls back data and original triggers', () async {
    final db = await open();
    addTearDown(db.close);
    await db.execute('DROP TABLE review_association');
    await db.execute('DROP TABLE review_decision_archive');
    await db.execute('DROP TRIGGER verification_event_archive_insert');
    await db.execute('DROP TRIGGER verification_event_no_decision_update');
    await db.execute('DROP TRIGGER discovery_candidate_association_insert');
    await db.execute('DROP TRIGGER discovery_candidate_association_update');
    await db.execute('DROP TRIGGER karaoke_video_association_insert');
    await db.execute('''
      CREATE TRIGGER verification_event_no_update BEFORE UPDATE ON verification_event
      BEGIN SELECT RAISE(ABORT, 'verification_event_immutable'); END
    ''');
    await db.execute('''
      CREATE TRIGGER verification_event_no_delete BEFORE DELETE ON verification_event
      BEGIN SELECT RAISE(ABORT, 'verification_event_immutable'); END
    ''');
    await db.execute('''
      CREATE TRIGGER karaoke_video_no_delete BEFORE DELETE ON karaoke_video
      BEGIN SELECT RAISE(ABORT, 'revoke_video_instead_of_deleting'); END
    ''');
    final beforeEvents = await db.query('verification_event');
    final beforeVideos = await db.query('karaoke_video');
    await expectLater(db.transaction((txn) async {
      await migrateCatalogToV16(txn);
      throw StateError('simulated failure before commit');
    }), throwsException);
    expect(await db.query('verification_event'), beforeEvents);
    expect(await db.query('karaoke_video'), beforeVideos);
    expect(await db.rawQuery("SELECT name FROM sqlite_master WHERE name = 'verification_event_no_delete'"),
      isNotEmpty);
    expect(await db.rawQuery("SELECT name FROM sqlite_master WHERE name = 'review_decision_archive'"),
      isEmpty);
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });

  test('successful videos.list refresh restores current metadata and timestamp', () async {
    final db = await open();
    addTearDown(db.close);
    var calls = 0;
    final lifecycle = ReviewMetadataLifecycle(db, apiKey: 'test-key',
      clock: () => now,
      identity: () async => const AndroidApiIdentity('test.app',
        '0000000000000000000000000000000000000000'),
      fetch: (uri, _) async {
        calls++;
        expect(uri.path, '/youtube/v3/videos');
        expect(uri.queryParameters['id']!.split(',').length, lessThanOrEqualTo(50));
        return {'items': [
          for (final videoId in uri.queryParameters['id']!.split(','))
            {'id': videoId, 'snippet': {'title': 'Fresh title',
              'channelTitle': 'Fresh channel'},
             'status': {'privacyStatus': 'public', 'embeddable': true}},
        ]};
      });
    await Future.wait([lifecycle.run(), lifecycle.run()]);
    expect(calls, 1);
    expect((await db.query('review_association',
      where: 'video_id = ?', whereArgs: [id])).single['fetched_at_ms'],
      now.millisecondsSinceEpoch);
    expect((await db.query('karaoke_video', where: 'video_id = ?',
      whereArgs: [id])).single['original_title'], 'Fresh title');
    await lifecycle.run();
    expect(calls, 1);
  });

  test('unrefreshable legacy links disappear while decisions remain', () async {
    final db = await open();
    addTearDown(db.close);
    final decisions = (await db.query('review_decision_archive')).length;
    final lifecycle = ReviewMetadataLifecycle(db, apiKey: 'test-key',
      clock: () => now,
      identity: () async => const AndroidApiIdentity('test.app',
        '0000000000000000000000000000000000000000'),
      fetch: (ids, identity) async => throw StateError('offline'));
    await lifecycle.run();
    expect(await db.query('review_association'), isEmpty);
    expect(await db.query('verification_event'), isEmpty);
    expect(await db.query('karaoke_video'), isEmpty);
    expect(await db.query('discovery_candidate'), isEmpty);
    expect((await db.query('review_decision_archive')).length, decisions);
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });

  test('unverifiable library details expire without losing user activity', () async {
    final db = await open();
    addTearDown(db.close);
    final store = MyLibraryStore(db);
    await store.saveFavorite(const LibraryFavorite(
      key: 'video:zF0fItihuAo', videoId: id, sourceId: id,
      title: 'Old video title', artist: 'Old artist',
      channel: 'Old channel', queueTitle: 'Old video title',
      addedAtMs: 1234));
    await db.insert('library_history_cache', {
      'tv_id': 'tv', 'session_id': 'session', 'playback_id': 'play-1',
      'video_id': id, 'title': 'Old video title', 'artist': 'Old artist',
      'channel': 'Old channel', 'played_at_ms': 5678,
      'duration_ms': 111, 'metadata_fetched_at_ms': 0,
    });
    final favoriteKey = (await store.favorites()).single.key;
    final lifecycle = ReviewMetadataLifecycle(db, apiKey: '', clock: () => now);
    await lifecycle.run();
    final favorite = (await store.favorites()).single;
    expect(favorite.key, favoriteKey);
    expect(favorite.addedAtMs, 1234);
    expect(favorite.videoId, isEmpty);
    expect(favorite.title, isEmpty);
    final history = (await store.cachedTvHistory('tv', 'session')).single;
    expect(history.playbackId, 'play-1');
    expect(history.playedAtMs, 5678);
    expect(history.videoId, isEmpty);
    expect(history.title, isEmpty);
  });
}
