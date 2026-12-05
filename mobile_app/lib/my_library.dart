import 'package:sqflite/sqflite.dart';

import 'catalog/catalog_database.dart';
import 'feasibility/shared_session.dart';

/// A favorite belongs to this installation; source-only entries open karaoke search.
class LibraryFavorite {
  const LibraryFavorite({required this.key, required this.title, this.artist = '',
    this.videoId = '', this.sourceId = '', this.channel = '', this.queueTitle = '',
    this.thumbnailUrl = '', this.durationMs = 0, required this.addedAtMs});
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

  Map<String, Object?> toRow() => {'song_key': key, 'video_id': videoId,
    'source_id': sourceId, 'title': title, 'queue_title': queueTitle, 'artist': artist,
    'channel': channel, 'thumbnail_url': thumbnailUrl,
    'duration_ms': durationMs, 'added_at_ms': addedAtMs};
  static LibraryFavorite fromRow(Map<String, Object?> row) => LibraryFavorite(
    key: row['song_key'] as String, videoId: row['video_id'] as String,
    sourceId: row['source_id'] as String, title: row['title'] as String,
    artist: row['artist'] as String, channel: row['channel'] as String,
    queueTitle: row['queue_title'] as String,
    thumbnailUrl: row['thumbnail_url'] as String,
    durationMs: row['duration_ms'] as int, addedAtMs: row['added_at_ms'] as int);
}

abstract class MyLibraryAccess {
  Future<List<LibraryFavorite>> favorites();
  Future<void> saveFavorite(LibraryFavorite song);
  Future<void> removeFavorite(String key);
  Future<void> saveTvHistory(String tvId, String sessionId, List<SharedPlayedSong> songs);
  Future<List<SharedPlayedSong>> cachedTvHistory(String tvId, String sessionId);
}

class MyLibraryStore implements MyLibraryAccess {
  MyLibraryStore(this.db);
  final Database db;
  static Future<MyLibraryStore> open() async => MyLibraryStore(await openCatalogDatabase());

  @override
  Future<List<LibraryFavorite>> favorites() async => (await db.query(
    'library_favorite', orderBy: 'added_at_ms DESC, song_key ASC',
  )).map(LibraryFavorite.fromRow).toList(growable: false);

  @override
  Future<void> saveFavorite(LibraryFavorite song) async => db.insert(
    'library_favorite', song.toRow(), conflictAlgorithm: ConflictAlgorithm.replace);
  @override
  Future<void> removeFavorite(String key) async => db.delete('library_favorite',
    where: 'song_key = ?', whereArgs: [key]);

  @override
  Future<void> saveTvHistory(String tvId, String sessionId,
      List<SharedPlayedSong> songs) async {
    if (tvId.isEmpty || sessionId.isEmpty) return;
    await db.transaction((txn) async {
      await txn.delete('library_history_cache',
        where: 'tv_id = ? AND session_id = ?', whereArgs: [tvId, sessionId]);
      for (final song in songs.take(50)) {
        await txn.insert('library_history_cache', {
          'tv_id': tvId, 'session_id': sessionId,
          'playback_id': song.playbackId, 'video_id': song.videoId,
          'title': song.title, 'artist': song.artist, 'channel': song.channel,
          'played_at_ms': song.playedAtMs, 'duration_ms': song.durationMs,
        });
      }
    });
  }

  @override
  Future<List<SharedPlayedSong>> cachedTvHistory(String tvId, String sessionId) async {
    if (tvId.isEmpty || sessionId.isEmpty) return const [];
    return (await db.query('library_history_cache',
      where: 'tv_id = ? AND session_id = ?', whereArgs: [tvId, sessionId],
      orderBy: 'played_at_ms DESC, playback_id DESC', limit: 50,
    )).map((row) => SharedPlayedSong(
      playbackId: row['playback_id'] as String,
      videoId: row['video_id'] as String,
      title: row['title'] as String, artist: row['artist'] as String,
      channel: row['channel'] as String,
      playedAtMs: row['played_at_ms'] as int,
      durationMs: row['duration_ms'] as int,
    )).toList(growable: false);
  }
}
