import 'package:sqflite/sqflite.dart';

/// Complete source-index catalog. The v10 tables remain intact for audit and
/// rollback; the new tables keep one canonical song and every printed row.
Future<void> migrateCatalogToV11(DatabaseExecutor db) async {
  await db.execute('''
    CREATE TABLE songbook_song (
      id TEXT PRIMARY KEY,
      source_volume TEXT NOT NULL,
      original_number TEXT NOT NULL,
      title TEXT NOT NULL CHECK (length(trim(title)) > 0),
      artist TEXT NOT NULL,
      category TEXT NOT NULL CHECK (category IN
        ('OPM','International','Visayan','Ilocano','Needs review')),
      classification_reason TEXT NOT NULL,
      source_page INTEGER NOT NULL CHECK (source_page BETWEEN 1 AND 78),
      search_title TEXT NOT NULL,
      search_artist TEXT NOT NULL
    )
  ''');
  await db.execute('''
    CREATE TABLE songbook_reference (
      id TEXT PRIMARY KEY,
      song_id TEXT NOT NULL REFERENCES songbook_song(id) ON DELETE CASCADE,
      original_number TEXT NOT NULL,
      title TEXT NOT NULL,
      artist TEXT NOT NULL,
      source_page INTEGER NOT NULL CHECK (source_page BETWEEN 1 AND 78),
      source_column INTEGER NOT NULL CHECK (source_column BETWEEN 1 AND 3)
    )
  ''');
  await db.execute('CREATE INDEX songbook_song_browse_idx ON songbook_song (category, search_title, search_artist, original_number)');
  await db.execute('CREATE INDEX songbook_reference_song_idx ON songbook_reference (song_id)');
  await db.execute('CREATE INDEX songbook_reference_number_idx ON songbook_reference (original_number, song_id)');
}
