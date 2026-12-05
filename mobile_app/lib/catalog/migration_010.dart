import 'package:sqflite/sqflite.dart';

/// Separate source-index metadata. Platinum numbers are strings and may collide
/// in the printed source; they are not K-OKE's historical song numbers.
Future<void> migrateCatalogToV10(DatabaseExecutor db) async {
  await db.execute('''
    CREATE TABLE songbook_import (
      source_volume TEXT PRIMARY KEY,
      catalog_version TEXT NOT NULL,
      imported_at_ms INTEGER NOT NULL,
      row_count INTEGER NOT NULL CHECK (row_count >= 0)
    )
  ''');
  await db.execute('''
    CREATE TABLE songbook_entry (
      id TEXT PRIMARY KEY,
      source_volume TEXT NOT NULL,
      source_page INTEGER NOT NULL CHECK (source_page BETWEEN 1 AND 78),
      source_column INTEGER NOT NULL CHECK (source_column BETWEEN 1 AND 3),
      original_number TEXT NOT NULL,
      title TEXT NOT NULL CHECK (length(trim(title)) > 0),
      artist TEXT NOT NULL,
      category TEXT CHECK (category IN ('OPM','International')),
      classification_status TEXT NOT NULL CHECK (classification_status IN
        ('included','needs_review','excluded_visayan','excluded_ilocano')),
      classification_reason TEXT NOT NULL,
      search_title TEXT NOT NULL,
      search_artist TEXT NOT NULL,
      CHECK ((classification_status = 'included') = (category IS NOT NULL))
    )
  ''');
  await db.execute(
    'CREATE INDEX songbook_browse_idx ON songbook_entry (classification_status, category, search_title, original_number)',
  );
  await db.execute(
    'CREATE INDEX songbook_number_idx ON songbook_entry (classification_status, original_number)',
  );
  await db.execute(
    'CREATE INDEX songbook_artist_idx ON songbook_entry (classification_status, category, search_artist)',
  );
}
