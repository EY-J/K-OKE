import 'package:sqflite/sqflite.dart';

const catalogSchemaVersion = 14;

/// First phone-only metadata schema. It deliberately contains no media bytes.
Future<void> migrateCatalogToV1(DatabaseExecutor db) async {
  await db.execute('''
    CREATE TABLE song (
      id TEXT PRIMARY KEY,
      song_number INTEGER NOT NULL UNIQUE CHECK (song_number > 0),
      title TEXT NOT NULL CHECK (length(trim(title)) > 0),
      artist TEXT NOT NULL CHECK (length(trim(artist)) > 0),
      language TEXT NOT NULL CHECK (length(trim(language)) > 0),
      created_at_ms INTEGER NOT NULL,
      retired_at_ms INTEGER
    )
  ''');
  await db.execute('''
    CREATE TRIGGER song_number_immutable BEFORE UPDATE OF song_number ON song
    WHEN NEW.song_number != OLD.song_number
    BEGIN SELECT RAISE(ABORT, 'song_number_immutable'); END
  ''');
  await db.execute('''
    CREATE TRIGGER song_delete_forbidden BEFORE DELETE ON song
    BEGIN SELECT RAISE(ABORT, 'retire_song_instead_of_deleting'); END
  ''');
  await db.execute('''
    CREATE TABLE category (
      code TEXT PRIMARY KEY,
      label TEXT NOT NULL UNIQUE,
      display_order INTEGER NOT NULL UNIQUE
    )
  ''');
  await db.execute('''
    CREATE TABLE song_category (
      song_id TEXT NOT NULL REFERENCES song(id) ON DELETE RESTRICT,
      category_code TEXT NOT NULL REFERENCES category(code) ON DELETE RESTRICT,
      PRIMARY KEY (song_id, category_code)
    )
  ''');
  await db.execute('''
    CREATE TABLE discovery_candidate (
      video_id TEXT PRIMARY KEY CHECK (length(video_id) = 11),
      original_title TEXT NOT NULL,
      description TEXT NOT NULL,
      channel_title TEXT NOT NULL,
      thumbnail_url TEXT,
      discovered_at_ms INTEGER NOT NULL,
      review_state TEXT NOT NULL DEFAULT 'pending'
        CHECK (review_state IN ('pending', 'approved', 'rejected', 'revoked'))
    )
  ''');
  await db.execute('''
    CREATE TABLE verification_event (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      video_id TEXT NOT NULL CHECK (length(video_id) = 11),
      song_id TEXT REFERENCES song(id) ON DELETE RESTRICT,
      decision TEXT NOT NULL CHECK (decision IN ('approved', 'rejected', 'revoked')),
      reviewer TEXT NOT NULL CHECK (length(trim(reviewer)) > 0),
      reviewed_at_ms INTEGER NOT NULL,
      notes TEXT NOT NULL CHECK (length(trim(notes)) > 0),
      karaoke_content_confirmed INTEGER NOT NULL CHECK (karaoke_content_confirmed IN (0, 1)),
      picture_confirmed INTEGER NOT NULL CHECK (picture_confirmed IN (0, 1)),
      audio_confirmed INTEGER NOT NULL CHECK (audio_confirmed IN (0, 1)),
      embedding_confirmed INTEGER NOT NULL CHECK (embedding_confirmed IN (0, 1)),
      CHECK (decision != 'approved' OR (
        song_id IS NOT NULL AND karaoke_content_confirmed = 1 AND
        picture_confirmed = 1 AND audio_confirmed = 1 AND embedding_confirmed = 1
      ))
    )
  ''');
  await db.execute('''
    CREATE TRIGGER verification_event_no_update BEFORE UPDATE ON verification_event
    BEGIN SELECT RAISE(ABORT, 'verification_event_immutable'); END
  ''');
  await db.execute('''
    CREATE TRIGGER verification_event_no_delete BEFORE DELETE ON verification_event
    BEGIN SELECT RAISE(ABORT, 'verification_event_immutable'); END
  ''');
  await db.execute('''
    CREATE TABLE karaoke_video (
      video_id TEXT PRIMARY KEY CHECK (length(video_id) = 11),
      song_id TEXT NOT NULL REFERENCES song(id) ON DELETE RESTRICT,
      original_title TEXT,
      channel_title TEXT,
      thumbnail_url TEXT,
      karaoke_type TEXT NOT NULL
        CHECK (karaoke_type IN ('lyrics_video', 'minus_one', 'instrumental_backing')),
      verification_status TEXT NOT NULL
        CHECK (verification_status IN ('approved', 'revoked')),
      verified_at_ms INTEGER NOT NULL,
      metadata_checked_at_ms INTEGER NOT NULL,
      available INTEGER NOT NULL CHECK (available IN (0, 1)),
      approval_event_id INTEGER NOT NULL REFERENCES verification_event(id) ON DELETE RESTRICT,
      CHECK (available = 0 OR (original_title IS NOT NULL AND channel_title IS NOT NULL))
    )
  ''');
  await db.execute('''
    CREATE TRIGGER karaoke_video_approval_insert BEFORE INSERT ON karaoke_video
    WHEN NEW.verification_status = 'approved' AND NOT EXISTS (
      SELECT 1 FROM verification_event e WHERE e.id = NEW.approval_event_id
        AND e.decision = 'approved' AND e.video_id = NEW.video_id
        AND e.song_id = NEW.song_id AND e.reviewed_at_ms = NEW.verified_at_ms
    )
    BEGIN SELECT RAISE(ABORT, 'approval_event_required'); END
  ''');
  await db.execute('''
    CREATE TRIGGER karaoke_video_approval_update
    BEFORE UPDATE OF verification_status, song_id, approval_event_id, verified_at_ms
    ON karaoke_video
    WHEN NEW.verification_status = 'approved' AND NOT EXISTS (
      SELECT 1 FROM verification_event e WHERE e.id = NEW.approval_event_id
        AND e.decision = 'approved' AND e.video_id = NEW.video_id
        AND e.song_id = NEW.song_id AND e.reviewed_at_ms = NEW.verified_at_ms
    )
    BEGIN SELECT RAISE(ABORT, 'approval_event_required'); END
  ''');
  await db.execute('''
    CREATE TRIGGER karaoke_video_id_immutable BEFORE UPDATE OF video_id ON karaoke_video
    WHEN NEW.video_id != OLD.video_id
    BEGIN SELECT RAISE(ABORT, 'video_id_immutable'); END
  ''');
  await db.execute('''
    CREATE TRIGGER karaoke_video_no_delete BEFORE DELETE ON karaoke_video
    BEGIN SELECT RAISE(ABORT, 'revoke_video_instead_of_deleting'); END
  ''');
  await db.execute('CREATE INDEX song_title_idx ON song(title COLLATE NOCASE)');
  await db.execute(
    'CREATE INDEX song_artist_idx ON song(artist COLLATE NOCASE)',
  );
  await db.execute(
    'CREATE INDEX song_category_code_idx ON song_category(category_code)',
  );
  await db.execute(
    'CREATE INDEX candidate_review_idx ON discovery_candidate(review_state)',
  );
  await db.execute('CREATE INDEX video_song_idx ON karaoke_video(song_id)');
  await db.execute(
    'CREATE INDEX event_video_idx ON verification_event(video_id, id)',
  );

  const categories = <(String, String)>[
    ('opm', 'OPM'),
    ('international', 'International'),
    ('classics', 'Classics'),
    ('love_songs', 'Love Songs'),
    ('duets', 'Duets'),
    ('pop', 'Pop'),
    ('rock', 'Rock'),
    ('80s_90s', '80s and 90s'),
    ('christmas', 'Christmas'),
    ('worship', 'Worship'),
    ('kids_family', 'Kids and Family'),
  ];
  for (var index = 0; index < categories.length; index++) {
    await db.insert('category', {
      'code': categories[index].$1,
      'label': categories[index].$2,
      'display_order': index,
    });
  }
}
