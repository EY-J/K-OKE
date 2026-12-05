import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/catalog/catalog_database.dart';
import 'package:koke_mobile/feasibility/shared_session.dart';
import 'package:koke_mobile/my_library.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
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
      expect((await reopened.favorites()).single.title, 'Song');
      await reopened.removeFavorite(favorite.key);
      expect(await reopened.favorites(), isEmpty);
      await reopened.db.close();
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
      final old = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(version: 13));
      await old.close();
      final db = await openCatalogDatabase(factory: databaseFactoryFfi, path: path);
      expect(await db.getVersion(), 14);
      expect(await db.rawQuery("SELECT name FROM sqlite_master WHERE name = 'library_favorite'"),
        isNotEmpty);
      await db.close();
    } finally {
      await directory.delete(recursive: true);
    }
  });
}
