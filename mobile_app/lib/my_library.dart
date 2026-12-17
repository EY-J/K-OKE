import 'dart:math';

import 'package:sqflite/sqflite.dart';

import 'catalog/catalog_database.dart';
import 'feasibility/shared_session.dart';

/// A favorite belongs to this installation; source-only entries open karaoke search.
class LibraryFavorite {
  const LibraryFavorite({
    required this.key,
    required this.title,
    this.artist = '',
    this.videoId = '',
    this.sourceId = '',
    this.channel = '',
    this.queueTitle = '',
    this.thumbnailUrl = '',
    this.durationMs = 0,
    required this.addedAtMs,
    this.metadataFetchedAtMs = 0,
  });
  final String key;
  final String title;
  final String artist;
  final String videoId;
  final String sourceId;
  final String channel;
  final String queueTitle;
  final String thumbnailUrl;
  final int durationMs;
  final int addedAtMs;
  final int metadataFetchedAtMs;

  Map<String, Object?> toRow() => {
    'song_key': key,
    'video_id': videoId,
    'source_id': sourceId,
    'title': title,
    'queue_title': queueTitle,
    'artist': artist,
    'channel': channel,
    'thumbnail_url': thumbnailUrl,
    'duration_ms': durationMs,
    'added_at_ms': addedAtMs,
    'metadata_fetched_at_ms': metadataFetchedAtMs,
  };
  static LibraryFavorite fromRow(Map<String, Object?> row) => LibraryFavorite(
    key: row['song_key'] as String,
    videoId: row['video_id'] as String,
    sourceId: row['source_id'] as String,
    title: row['title'] as String,
    artist: row['artist'] as String,
    channel: row['channel'] as String,
    queueTitle: row['queue_title'] as String,
    thumbnailUrl: row['thumbnail_url'] as String,
    durationMs: row['duration_ms'] as int,
    addedAtMs: row['added_at_ms'] as int,
    metadataFetchedAtMs: row['metadata_fetched_at_ms'] as int? ?? 0,
  );
}

abstract class MyLibraryAccess {
  Future<List<LibraryFavorite>> favorites();
  Future<void> saveFavorite(LibraryFavorite song);
  Future<void> removeFavorite(String key);
  Future<void> saveTvHistory(
    String tvId,
    String sessionId,
    List<SharedPlayedSong> songs,
  );
  Future<List<SharedPlayedSong>> cachedTvHistory(String tvId, String sessionId);
  Future<Set<String>> hiddenTvHistory(String tvId, String sessionId);
  Future<void> hideTvHistory(String tvId, String sessionId, String playbackId);
}

class MyLibraryStore implements MyLibraryAccess {
  MyLibraryStore(this.db);
  final Database db;
  static Future<MyLibraryStore> open() async =>
      MyLibraryStore(await openCatalogDatabase());

  /// Removes only this installation's Favorites and cached/hidden TV history.
  /// Catalog songs and immutable review decisions live in separate tables.
  Future<void> clearLocalLibrary() => db.transaction((txn) async {
    await txn.delete('library_favorite');
    await txn.delete('library_history_cache');
    await txn.delete('library_history_hidden');
  });

  @override
  Future<List<LibraryFavorite>> favorites() async => (await db.query(
    'library_favorite',
    orderBy: 'added_at_ms DESC, song_key ASC',
  )).map(LibraryFavorite.fromRow).toList(growable: false);

  @override
  Future<void> saveFavorite(LibraryFavorite song) async {
    await db.transaction((txn) async {
      final online = song.videoId.isNotEmpty;
      final existing = await txn.query(
        'library_favorite',
        columns: ['song_key'],
        where: online ? 'video_id = ?' : 'song_key = ?',
        whereArgs: [online ? song.videoId : song.key],
        limit: 1,
      );
      if (existing.isNotEmpty) return;
      final row = song.toRow();
      if (online) {
        row['song_key'] =
            'favorite:${List<int>.generate(16, (_) => Random.secure().nextInt(256)).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join()}';
      }
      await txn.insert(
        'library_favorite',
        row,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    });
  }

  @override
  Future<void> removeFavorite(String key) async =>
      db.delete('library_favorite', where: 'song_key = ?', whereArgs: [key]);

  @override
  Future<Set<String>> hiddenTvHistory(String tvId, String sessionId) async {
    if (tvId.isEmpty || sessionId.isEmpty) return {};
    final rows = await db.query(
      'library_history_hidden',
      columns: ['playback_id'],
      where: 'tv_id = ? AND session_id = ?',
      whereArgs: [tvId, sessionId],
    );
    return rows.map((row) => row['playback_id'] as String).toSet();
  }

  @override
  Future<void> hideTvHistory(
    String tvId,
    String sessionId,
    String playbackId,
  ) async {
    if (tvId.isEmpty || sessionId.isEmpty || playbackId.isEmpty) {
      throw ArgumentError('A paired TV playback entry is required');
    }
    await db.transaction((txn) async {
      await txn.insert('library_history_hidden', {
        'tv_id': tvId,
        'session_id': sessionId,
        'playback_id': playbackId,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      await txn.delete(
        'library_history_cache',
        where: 'tv_id = ? AND session_id = ? AND playback_id = ?',
        whereArgs: [tvId, sessionId, playbackId],
      );
    });
  }

  @override
  Future<void> saveTvHistory(
    String tvId,
    String sessionId,
    List<SharedPlayedSong> songs,
  ) async {
    if (tvId.isEmpty || sessionId.isEmpty) return;
    await db.transaction((txn) async {
      final hiddenRows = await txn.query(
        'library_history_hidden',
        columns: ['playback_id'],
        where: 'tv_id = ? AND session_id = ?',
        whereArgs: [tvId, sessionId],
      );
      final hidden = hiddenRows.map((row) => row['playback_id']).toSet();
      final previous = await txn.query(
        'library_history_cache',
        where: 'tv_id = ? AND session_id = ?',
        whereArgs: [tvId, sessionId],
      );
      final priorByPlayback = {
        for (final row in previous) row['playback_id'] as String: row,
      };
      await txn.delete(
        'library_history_cache',
        where: 'tv_id = ? AND session_id = ?',
        whereArgs: [tvId, sessionId],
      );
      for (final song in songs.take(50)) {
        if (hidden.contains(song.playbackId)) continue;
        final prior = priorByPlayback[song.playbackId];
        final priorTime = prior?['metadata_fetched_at_ms'] as int? ?? 0;
        final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
        final usePrior =
            song.metadataFetchedAtMs == 0 &&
            prior?['video_id'] == song.videoId &&
            priorTime > 0 &&
            priorTime <= nowMs &&
            nowMs - priorTime < const Duration(days: 30).inMilliseconds;
        final fetchedAt = usePrior ? priorTime : song.metadataFetchedAtMs;
        final valid =
            fetchedAt > 0 &&
            fetchedAt <= nowMs &&
            nowMs - fetchedAt < const Duration(days: 30).inMilliseconds;
        await txn.insert('library_history_cache', {
          'tv_id': tvId,
          'session_id': sessionId,
          'playback_id': song.playbackId,
          'video_id': song.videoId,
          'title': valid ? (usePrior ? prior!['title'] : song.title) : '',
          'artist': valid ? (usePrior ? prior!['artist'] : song.artist) : '',
          'channel': valid ? (usePrior ? prior!['channel'] : song.channel) : '',
          'played_at_ms': song.playedAtMs,
          'duration_ms': song.durationMs,
          'metadata_fetched_at_ms': valid ? fetchedAt : 0,
        });
      }
    });
  }

  @override
  Future<List<SharedPlayedSong>> cachedTvHistory(
    String tvId,
    String sessionId,
  ) async {
    if (tvId.isEmpty || sessionId.isEmpty) return const [];
    final hidden = await hiddenTvHistory(tvId, sessionId);
    return (await db.query(
          'library_history_cache',
          where: 'tv_id = ? AND session_id = ?',
          whereArgs: [tvId, sessionId],
          orderBy: 'played_at_ms DESC, playback_id DESC',
          limit: 50,
        ))
        .where((row) => !hidden.contains(row['playback_id']))
        .map(
          (row) => SharedPlayedSong(
            playbackId: row['playback_id'] as String,
            videoId: row['video_id'] as String,
            title: row['title'] as String,
            artist: row['artist'] as String,
            channel: row['channel'] as String,
            playedAtMs: row['played_at_ms'] as int,
            durationMs: row['duration_ms'] as int,
            metadataFetchedAtMs: row['metadata_fetched_at_ms'] as int,
          ),
        )
        .toList(growable: false);
  }
}
