import 'package:sqflite/sqflite.dart';

/// Versioned, transactional split of permanent decisions and temporary links.
/// Legacy free-text notes are omitted from the permanent audit, as authorized:
/// their provenance cannot be established. A failed onUpgrade rolls back both
/// row edits and trigger changes. The sequence was also tested on a copy of an
/// installed V14 catalog (five decisions and five video rows).
Future<void> migrateCatalogToV16(DatabaseExecutor db) async {
  await db.execute('''
    CREATE TABLE review_decision_archive (
      id TEXT PRIMARY KEY NOT NULL,
      source_event_id INTEGER NOT NULL UNIQUE,
      song_id TEXT REFERENCES song(id) ON DELETE RESTRICT,
      decision TEXT NOT NULL CHECK (decision IN ('approved', 'rejected', 'revoked')),
      reviewer TEXT NOT NULL,
      reviewed_at_ms INTEGER NOT NULL,
      karaoke_content_confirmed INTEGER NOT NULL,
      picture_confirmed INTEGER NOT NULL,
      audio_confirmed INTEGER NOT NULL,
      embedding_confirmed INTEGER NOT NULL
    )
  ''');
  await db.execute('''
    INSERT INTO review_decision_archive
      (id, source_event_id, song_id, decision, reviewer, reviewed_at_ms,
       karaoke_content_confirmed, picture_confirmed, audio_confirmed,
       embedding_confirmed)
    SELECT lower(hex(randomblob(16))), id, song_id, decision, reviewer,
      reviewed_at_ms, karaoke_content_confirmed, picture_confirmed,
      audio_confirmed, embedding_confirmed
    FROM verification_event
  ''');
  final original = Sqflite.firstIntValue(await db.rawQuery(
    'SELECT COUNT(*) FROM verification_event'));
  final archived = Sqflite.firstIntValue(await db.rawQuery(
    'SELECT COUNT(*) FROM review_decision_archive'));
  if (original != archived ||
      (await db.rawQuery('PRAGMA foreign_key_check')).isNotEmpty) {
    throw StateError('Review archive migration integrity check failed');
  }
  await db.execute('''
    CREATE TABLE review_association (
      video_id TEXT PRIMARY KEY CHECK (length(video_id) = 11),
      review_id TEXT REFERENCES review_decision_archive(id) ON DELETE RESTRICT,
      fetched_at_ms INTEGER NOT NULL DEFAULT 0,
      previously_available INTEGER NOT NULL DEFAULT 0
        CHECK (previously_available IN (0, 1))
    )
  ''');
  await db.execute('''
    CREATE TABLE metadata_refresh_state (
      id INTEGER PRIMARY KEY CHECK (id = 1),
      last_attempt_ms INTEGER NOT NULL
    )
  ''');
  await db.insert('metadata_refresh_state', {'id': 1, 'last_attempt_ms': 0});
  await db.execute('''
    INSERT INTO review_association(video_id, review_id, fetched_at_ms)
    SELECT e.video_id, a.id, 0
    FROM verification_event e JOIN review_decision_archive a
      ON a.source_event_id = e.id
    WHERE e.id = (SELECT MAX(last.id) FROM verification_event last
                  WHERE last.video_id = e.video_id)
  ''');
  await db.execute('''
    INSERT OR IGNORE INTO review_association(video_id, review_id, fetched_at_ms)
    SELECT video_id, NULL, 0 FROM discovery_candidate
  ''');
  await db.execute('''
    UPDATE review_association SET previously_available = 1
    WHERE video_id IN (SELECT video_id FROM karaoke_video WHERE available = 1)
  ''');
  final uniqueVideos = Sqflite.firstIntValue(await db.rawQuery('''
    SELECT COUNT(*) FROM (
      SELECT video_id FROM verification_event
      UNION SELECT video_id FROM discovery_candidate
    )
  '''));
  final linkedVideos = Sqflite.firstIntValue(await db.rawQuery(
    'SELECT COUNT(*) FROM review_association'));
  if (uniqueVideos != linkedVideos ||
      (await db.rawQuery('PRAGMA foreign_key_check')).isNotEmpty) {
    throw StateError('Review association migration integrity check failed');
  }
  await db.execute('''
    CREATE TRIGGER review_decision_archive_no_update
    BEFORE UPDATE ON review_decision_archive
    BEGIN SELECT RAISE(ABORT, 'review_decision_immutable'); END
  ''');
  await db.execute('''
    CREATE TRIGGER review_decision_archive_no_delete
    BEFORE DELETE ON review_decision_archive
    BEGIN SELECT RAISE(ABORT, 'review_decision_immutable'); END
  ''');
  // The legacy event/video tables become expirable associations only after
  // their independent audit has been copied and validated above.
  await db.execute('DROP TRIGGER verification_event_no_update');
  await db.execute('DROP TRIGGER verification_event_no_delete');
  await db.execute('DROP TRIGGER karaoke_video_no_delete');
  await db.execute('''
    CREATE TRIGGER verification_event_archive_insert
    AFTER INSERT ON verification_event
    BEGIN
      INSERT INTO review_decision_archive
        (id, source_event_id, song_id, decision, reviewer, reviewed_at_ms,
         karaoke_content_confirmed, picture_confirmed, audio_confirmed,
         embedding_confirmed)
      VALUES (lower(hex(randomblob(16))), NEW.id, NEW.song_id, NEW.decision,
              NEW.reviewer, NEW.reviewed_at_ms, NEW.karaoke_content_confirmed,
              NEW.picture_confirmed, NEW.audio_confirmed,
              NEW.embedding_confirmed);
      INSERT OR REPLACE INTO review_association(video_id, review_id, fetched_at_ms)
      SELECT NEW.video_id, id, 0 FROM review_decision_archive
        WHERE source_event_id = NEW.id;
    END
  ''');
  await db.execute('''
    CREATE TRIGGER verification_event_no_decision_update
    BEFORE UPDATE OF decision, reviewer, reviewed_at_ms, song_id,
      karaoke_content_confirmed, picture_confirmed, audio_confirmed,
      embedding_confirmed ON verification_event
    BEGIN SELECT RAISE(ABORT, 'review_decision_immutable'); END
  ''');
  await db.execute('''
    CREATE TRIGGER discovery_candidate_association_insert
    AFTER INSERT ON discovery_candidate
    BEGIN
      INSERT OR IGNORE INTO review_association(video_id, review_id, fetched_at_ms)
      VALUES (NEW.video_id, NULL, 0);
    END
  ''');
  await db.execute('''
    CREATE TRIGGER discovery_candidate_association_update
    AFTER UPDATE OF original_title, description, channel_title, thumbnail_url
      ON discovery_candidate
    WHEN NEW.discovered_at_ms != 0
    BEGIN
      UPDATE review_association SET fetched_at_ms = 0
        WHERE video_id = NEW.video_id;
    END
  ''');
  await db.execute('''
    CREATE TRIGGER karaoke_video_association_insert
    AFTER INSERT ON karaoke_video
    BEGIN
      UPDATE review_association SET previously_available = NEW.available
        WHERE video_id = NEW.video_id;
    END
  ''');
  // Unknown-age legacy details cannot be assigned the upgrade time. Preserve
  // IDs temporarily for videos.list revalidation, while hiding old details.
  await db.update('verification_event', {'notes': 'Legacy note unavailable'});
  await db.update('karaoke_video', {
    'original_title': null, 'channel_title': null, 'thumbnail_url': null,
    'metadata_checked_at_ms': 0, 'available': 0,
  });
  await db.update('discovery_candidate', {
    'original_title': '', 'description': '', 'channel_title': '',
    'thumbnail_url': null, 'discovered_at_ms': 0,
  });
  if ((await db.rawQuery('PRAGMA foreign_key_check')).isNotEmpty ||
      Sqflite.firstIntValue(await db.rawQuery(
        'SELECT COUNT(*) FROM review_decision_archive')) != original) {
    throw StateError('Review migration postcondition failed');
  }
  await db.execute('''
    ALTER TABLE library_favorite
      ADD COLUMN metadata_fetched_at_ms INTEGER NOT NULL DEFAULT 0
  ''');
  await db.execute('''
    ALTER TABLE library_history_cache
      ADD COLUMN metadata_fetched_at_ms INTEGER NOT NULL DEFAULT 0
  ''');
  final favoritesBefore = Sqflite.firstIntValue(await db.rawQuery(
    'SELECT COUNT(*) FROM library_favorite'));
  // The UI now resolves a current online favorite by its temporary video_id;
  // its permanent primary key may therefore be independent of YouTube.
  await db.execute('''
    UPDATE library_favorite
    SET song_key = 'favorite:' || lower(hex(randomblob(16)))
    WHERE song_key LIKE 'video:%'
  ''');
  final favoritesAfter = Sqflite.firstIntValue(await db.rawQuery(
    'SELECT COUNT(*) FROM library_favorite'));
  if (favoritesBefore != favoritesAfter) {
    throw StateError('Favorite identity migration integrity check failed');
  }
}
