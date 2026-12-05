import 'package:sqflite/sqflite.dart';

/// Phone-owned queue checkpoint. No catalog row or approval record changes.
Future<void> migrateCatalogToV5(DatabaseExecutor db) async {
  await db.execute('''
    CREATE TABLE queue_session (
      id INTEGER PRIMARY KEY CHECK (id = 1),
      revision INTEGER NOT NULL CHECK (revision >= 0),
      payload TEXT NOT NULL CHECK (length(payload) > 0),
      updated_at_ms INTEGER NOT NULL
    )
  ''');
}
