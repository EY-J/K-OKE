import 'package:sqflite/sqflite.dart';

/// Phone-local hidden playback events; TV history itself remains authoritative.
Future<void> migrateCatalogToV15(DatabaseExecutor db) async {
  await db.execute('''
    CREATE TABLE library_history_hidden (
      tv_id TEXT NOT NULL,
      session_id TEXT NOT NULL,
      playback_id TEXT NOT NULL,
      PRIMARY KEY (tv_id, session_id, playback_id)
    )
  ''');
}
