import 'package:sqflite/sqflite.dart';

/// The owner reviewed and explicitly approved this exact TV IFrame video.
Future<void> migrateCatalogToV6(DatabaseExecutor db) async {
  const songId = 'zombie-the-cranberries';
  const videoId = 'aS2mCYOo12k';
  final existingSong = await db.query(
    'song',
    columns: ['id'],
    where: 'song_number = 2 OR id = ?',
    whereArgs: [songId],
  );
  if (existingSong.isNotEmpty) {
    throw StateError('Song 0002 or Zombie identity is already reserved');
  }
  final existingVideo = await db.query(
    'karaoke_video',
    columns: ['video_id'],
    where: 'video_id = ?',
    whereArgs: [videoId],
  );
  if (existingVideo.isNotEmpty) {
    throw StateError('Zombie video already belongs to a song');
  }
  final recordedAt = DateTime.now().toUtc().millisecondsSinceEpoch;
  final candidates = await db.query(
    'discovery_candidate',
    where: 'video_id = ?',
    whereArgs: [videoId],
  );
  if (candidates.isEmpty) {
    await db.insert('discovery_candidate', {
      'video_id': videoId,
      'original_title': 'Zombie - The Cranberries (Karaoke version hd)',
      'description': 'Private YouTube Data API discovery and official TV IFrame preview on 2026-11-19.',
      'channel_title': 'KaraokeyTV',
      'thumbnail_url': null,
      'discovered_at_ms': recordedAt,
      'review_state': 'pending',
    });
  } else if (candidates.single['review_state'] != 'pending') {
    throw StateError('Zombie candidate already has a review decision');
  }
  final candidate = (await db.query(
    'discovery_candidate',
    where: 'video_id = ?',
    whereArgs: [videoId],
  )).single;
  await db.insert('song', {
    'id': songId,
    'song_number': 2,
    'title': 'Zombie',
    'artist': 'The Cranberries',
    'language': 'English',
    'created_at_ms': recordedAt,
    'retired_at_ms': null,
  });
  await db.insert('song_category', {
    'song_id': songId,
    'category_code': 'international',
  });
  final eventId = await db.insert('verification_event', {
    'video_id': videoId,
    'song_id': songId,
    'decision': 'approved',
    'reviewer': 'Project owner',
    'reviewed_at_ms': recordedAt,
    'notes': 'Owner confirmed genuine audible karaoke backing and readable timed lyrics in the official paired TV IFrame preview, then explicitly approved this exact video for public song 0002 on 2026-11-20. Event timestamp records database entry.',
    'karaoke_content_confirmed': 1,
    'picture_confirmed': 1,
    'audio_confirmed': 1,
    'embedding_confirmed': 1,
  });
  await db.insert('karaoke_video', {
    'video_id': videoId,
    'song_id': songId,
    'original_title': candidate['original_title'],
    'channel_title': candidate['channel_title'],
    'thumbnail_url': candidate['thumbnail_url'],
    'karaoke_type': 'lyrics_video',
    'verification_status': 'approved',
    'verified_at_ms': recordedAt,
    'metadata_checked_at_ms': recordedAt,
    'available': 1,
    'approval_event_id': eventId,
  });
  await db.update(
    'discovery_candidate',
    {'review_state': 'approved'},
    where: 'video_id = ?',
    whereArgs: [videoId],
  );
}
