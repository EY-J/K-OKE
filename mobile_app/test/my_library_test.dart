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
import 'package:koke_mobile/catalog/review_metadata_lifecycle.dart';
import 'package:koke_mobile/feasibility/shared_session.dart';
import 'package:koke_mobile/my_library.dart';
import 'package:koke_mobile/songbook/songbook_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test('confirmed local library deletion leaves catalog and review tables intact', () async {
    final directory = await Directory.systemTemp.createTemp('koke-legal-delete-');
    final path = '${directory.path}${Platform.pathSeparator}catalog.db';
    try {
      final db = await openCatalogDatabase(factory: databaseFactoryFfi, path: path);
      final library = MyLibraryStore(db);
      await library.saveFavorite(const LibraryFavorite(
        key: 'songbook:disposable', title: 'Disposable', addedAtMs: 1,
      ));
      await db.insert('library_history_cache', {
        'tv_id': 'test-tv', 'session_id': 'test-session',
        'playback_id': 'test-playback', 'video_id': '', 'title': '',
        'artist': '', 'channel': '', 'played_at_ms': 1,
        'duration_ms': 0, 'metadata_fetched_at_ms': 0,
      });
      await db.insert('library_history_hidden', {
        'tv_id': 'test-tv', 'session_id': 'test-session',
        'playback_id': 'test-hidden',
      });
      final songCount = (await db.query('song')).length;
      final reviewCount = (await db.query('review_decision_archive')).length;
      await library.clearLocalLibrary();
      expect(await db.query('library_favorite'), isEmpty);
      expect(await db.query('library_history_cache'), isEmpty);
      expect(await db.query('library_history_hidden'), isEmpty);
      expect((await db.query('song')).length, songCount);
      expect((await db.query('review_decision_archive')).length, reviewCount);
      await db.close();
    } finally {
      await directory.delete(recursive: true);
    }
  });
  test('closing Songbook does not close the Favorites database', () async {
    final directory = await Directory.systemTemp.createTemp('koke-library-owner-');
    final path = '${directory.path}${Platform.pathSeparator}catalog.db';
    try {
      final libraryDb = await openCatalogDatabase(
        factory: databaseFactoryFfi,
        path: path,
      );
      final library = MyLibraryStore(libraryDb);
      final songbook = await SongbookRepository.open(
        factory: databaseFactoryFfi,
        path: path,
        loadAsset: () => File(songbookAssetPath).readAsString(),
        closeOnDispose: false,
      );
      expect(identical(libraryDb, songbook.db), isTrue);
      await songbook.close();
      await library.saveFavorite(const LibraryFavorite(
        key: 'songbook:sample',
        sourceId: 'sample',
        title: 'Sample',
        addedAtMs: 1,
      ));
      await library.saveFavorite(LibraryFavorite(
        key: 'video:ki6GPleDNPg',
        videoId: 'ki6GPleDNPg',
        title: 'Search result',
        queueTitle: 'Search result (Karaoke)',
        channel: 'Example channel',
        addedAtMs: 2,
        metadataFetchedAtMs: DateTime.now().millisecondsSinceEpoch,
      ));
      expect((await library.favorites()).map((song) => song.title),
          ['Search result', 'Sample']);
      await libraryDb.close();
      final reopened = await openCatalogDatabase(
        factory: databaseFactoryFfi,
        path: path,
      );
      final persisted = MyLibraryStore(reopened);
      expect((await persisted.favorites()).map((song) => song.title),
          ['Search result', 'Sample']);
      await persisted.removeFavorite((await persisted.favorites()).first.key);
      expect((await persisted.favorites()).single.title, 'Sample');
      await reopened.close();
    } finally {
      await directory.delete(recursive: true);
    }
  });
  test('fresh library and Songbook can open concurrently', () async {
    final directory = await Directory.systemTemp.createTemp('koke-library-open-');
    final path = '${directory.path}${Platform.pathSeparator}catalog.db';
    try {
      final opened = await Future.wait<Object>([
        openCatalogDatabase(factory: databaseFactoryFfi, path: path),
        SongbookRepository.open(
          factory: databaseFactoryFfi,
          path: path,
          loadAsset: () => File(songbookAssetPath).readAsString(),
          closeOnDispose: false,
        ),
      ]);
      final libraryDb = opened[0] as Database;
      final songbook = opened[1] as SongbookRepository;
      await songbook.close();
      await MyLibraryStore(libraryDb).saveFavorite(const LibraryFavorite(
        key: 'songbook:sample', title: 'Sample', addedAtMs: 1,
      ));
      expect((await libraryDb.query('library_favorite')).length, 1);
      await libraryDb.close();
    } finally {
      await directory.delete(recursive: true);
    }
  });
  test('concurrent Favorites saves commit atomically', () async {
    final db = await openCatalogDatabase(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    try {
      final library = MyLibraryStore(db);
      await db.execute('''
        CREATE TRIGGER reject_test_favorite BEFORE INSERT ON library_favorite
        WHEN NEW.title = 'Rejected' BEGIN SELECT RAISE(ABORT, 'test'); END
      ''');
      await Future.wait([
        for (var i = 0; i < 8; i++)
          library.saveFavorite(LibraryFavorite(
            key: 'songbook:$i', title: 'Song $i', addedAtMs: i,
          )),
      ]);
      await expectLater(
        library.saveFavorite(const LibraryFavorite(
          key: 'songbook:rejected', title: 'Rejected', addedAtMs: 9,
        )),
        throwsA(isA<Exception>()),
      );
      expect((await library.favorites()).length, 8);
      expect((await db.rawQuery('PRAGMA integrity_check')).single.values.single,
          'ok');
    } finally {
      await db.close();
    }
  });
  test('personal favorites persist, deduplicate, and remain removable', () async {
    final directory = await Directory.systemTemp.createTemp('koke-library-');
    final path = '${directory.path}${Platform.pathSeparator}catalog.db';
    try {
      final db = await openCatalogDatabase(factory: databaseFactoryFfi, path: path);
      final store = MyLibraryStore(db);
      const favorite = LibraryFavorite(key: 'video:ki6GPleDNPg',
        videoId: 'ki6GPleDNPg', title: 'Song', artist: 'Artist',
        channel: 'Karaoke Channel', queueTitle: 'Song (Karaoke Version)',
        thumbnailUrl: 'https://example.test/image',
        durationMs: 120000, addedAtMs: 10);
      await store.saveFavorite(favorite);
      await store.saveFavorite(favorite);
      expect((await store.favorites()).length, 1);
      expect((await store.favorites()).single.channel, 'Karaoke Channel');
      expect((await store.favorites()).single.queueTitle, 'Song (Karaoke Version)');
      await db.close();
      final reopened = MyLibraryStore(await openCatalogDatabase(
        factory: databaseFactoryFfi, path: path));
      try {
        final saved = (await reopened.favorites()).single;
        expect(saved.title, 'Song');
        await reopened.removeFavorite(saved.key);
        expect(await reopened.favorites(), isEmpty);
      } finally {
        await reopened.db.close();
      }
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test('TV history cache is session isolated and replaced by newer TV snapshot', () async {
    final db = await openCatalogDatabase(factory: databaseFactoryFfi,
      path: inMemoryDatabasePath);
    final store = MyLibraryStore(db);
    SharedPlayedSong song(String playbackId, int at) => SharedPlayedSong(
      playbackId: playbackId, videoId: 'ki6GPleDNPg', title: 'Song',
      artist: 'Artist', channel: 'Karaoke', playedAtMs: at, durationMs: 123);
    await store.saveTvHistory('tv-a', 'session-a', [song('p1', 1)]);
    expect((await store.cachedTvHistory('tv-a', 'session-a')).single.playbackId, 'p1');
    expect(await store.cachedTvHistory('tv-a', 'session-b'), isEmpty);
    await store.saveTvHistory('tv-a', 'session-a', [song('p2', 2)]);
    expect((await store.cachedTvHistory('tv-a', 'session-a')).single.playbackId, 'p2');
    await db.close();
  });

  test('existing catalog schema 13 upgrades to personal library tables', () async {
    final directory = await Directory.systemTemp.createTemp('koke-library-upgrade-');
    final path = '${directory.path}${Platform.pathSeparator}catalog.db';
    try {
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 13,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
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
          },
        ),
      );
      await old.close();
      final db = await openCatalogDatabase(factory: databaseFactoryFfi, path: path);
      try {
        expect(await db.getVersion(), catalogSchemaVersion);
        expect(await db.query('library_favorite'), isEmpty);
        expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      } finally {
        await db.close();
      }
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test('current online favorite keeps its metadata and original favorite time', () async {
    final directory = await Directory.systemTemp.createTemp('koke-favorite-current-');
    final path = '${directory.path}${Platform.pathSeparator}catalog.db';
    final now = DateTime.utc(2026, 12, 12);
    try {
      final db = await openCatalogDatabase(factory: databaseFactoryFfi, path: path);
      final store = MyLibraryStore(db);
      final favorite = LibraryFavorite(key: 'video:ki6GPleDNPg',
        videoId: 'ki6GPleDNPg', title: 'Song', artist: 'Artist',
        addedAtMs: 10, metadataFetchedAtMs: now.millisecondsSinceEpoch);
      await store.saveFavorite(favorite);
      await store.saveFavorite(LibraryFavorite(key: 'video:ki6GPleDNPg',
        videoId: 'ki6GPleDNPg', title: 'Duplicate', addedAtMs: 20,
        metadataFetchedAtMs: now.millisecondsSinceEpoch));
      await ReviewMetadataLifecycle(db, apiKey: '', clock: () => now).run();
      expect((await store.favorites()).length, 1);
      expect((await store.favorites()).single.title, 'Song');
      expect((await store.favorites()).single.addedAtMs, 10);
      await db.close();
      final reopened = MyLibraryStore(await openCatalogDatabase(
        factory: databaseFactoryFfi, path: path));
      expect((await reopened.favorites()).single.videoId, 'ki6GPleDNPg');
      await reopened.removeFavorite((await reopened.favorites()).single.key);
      expect(await reopened.favorites(), isEmpty);
      await reopened.db.close();
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test('Songbook favorite keeps its original time on duplicate saves', () async {
    final db = await openCatalogDatabase(factory: databaseFactoryFfi,
      path: inMemoryDatabasePath);
    final store = MyLibraryStore(db);
    await store.saveFavorite(const LibraryFavorite(key: 'songbook:one',
      sourceId: 'one', title: 'Song', addedAtMs: 10));
    await store.saveFavorite(const LibraryFavorite(key: 'songbook:one',
      sourceId: 'one', title: 'Duplicate', addedAtMs: 20));
    expect((await store.favorites()).length, 1);
    expect((await store.favorites()).single.addedAtMs, 10);
    await db.close();
  });
}
