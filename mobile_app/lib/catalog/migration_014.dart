import 'package:sqflite/sqflite.dart';

/// Personal favorites and a session-scoped cache of TV-authoritative history.
Future<void> migrateCatalogToV14(DatabaseExecutor db) async {
  await db.execute('''
    CREATE TABLE library_favorite (
      song_key TEXT PRIMARY KEY,
      video_id TEXT NOT NULL,
      source_id TEXT NOT NULL,
      title TEXT NOT NULL,
      queue_title TEXT NOT NULL,
      artist TEXT NOT NULL,
      channel TEXT NOT NULL,
      thumbnail_url TEXT NOT NULL,
      duration_ms INTEGER NOT NULL,
      added_at_ms INTEGER NOT NULL
    )
  ''');
  await db.execute('''
    CREATE TABLE library_history_cache (
      tv_id TEXT NOT NULL,
      session_id TEXT NOT NULL,
      playback_id TEXT NOT NULL,
      video_id TEXT NOT NULL,
      title TEXT NOT NULL,
      artist TEXT NOT NULL,
      channel TEXT NOT NULL,
      played_at_ms INTEGER NOT NULL,
      duration_ms INTEGER NOT NULL,
      PRIMARY KEY (tv_id, session_id, playback_id)
    )
  ''');
}
