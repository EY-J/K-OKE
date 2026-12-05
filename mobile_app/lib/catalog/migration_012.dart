import 'package:sqflite/sqflite.dart';

/// Device-local, anonymous discovery counters. No video IDs or participant data.
Future<void> migrateCatalogToV12(DatabaseExecutor db) async {
  await db.execute('''
    CREATE TABLE discovery_usage (
      song_id TEXT PRIMARY KEY REFERENCES songbook_song(id) ON DELETE CASCADE,
      selected_count INTEGER NOT NULL DEFAULT 0 CHECK (selected_count >= 0),
      queued_count INTEGER NOT NULL DEFAULT 0 CHECK (queued_count >= 0)
    )
  ''');
}
