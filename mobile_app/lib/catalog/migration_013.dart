import 'package:sqflite/sqflite.dart';

/// Anonymous per-device recommendation exposure history.
Future<void> migrateCatalogToV13(DatabaseExecutor db) async {
  await db.execute('''
    CREATE TABLE discovery_launch (
      id INTEGER PRIMARY KEY CHECK (id = 1),
      sequence INTEGER NOT NULL CHECK (sequence >= 0)
    )
  ''');
  await db.insert('discovery_launch', {'id': 1, 'sequence': 0});
  await db.execute('''
    CREATE TABLE discovery_history (
      song_id TEXT PRIMARY KEY REFERENCES songbook_song(id) ON DELETE CASCADE,
      last_launch INTEGER NOT NULL CHECK (last_launch >= 0),
      shown_count INTEGER NOT NULL CHECK (shown_count >= 0)
    )
  ''');
}
