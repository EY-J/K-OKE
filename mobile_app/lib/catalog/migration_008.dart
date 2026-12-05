import 'package:sqflite/sqflite.dart';

/// The owner confirmed audible backing and timed lyrics in the paired TV
/// IFrame, then separately approved this exact video as public song 0003.
Future<void> migrateCatalogToV8(DatabaseExecutor db) async {
  const songId = 'bahay-kubo-traditional';
  const videoId = 'gKQSNuRQZJ0';
  final existingSong = await db.query(
    'song',
    columns: ['id'],
    where: 'song_number = 3 OR id = ?',
    whereArgs: [songId],
  );
  if (existingSong.isNotEmpty) {
    throw StateError('Song 0003 or Bahay Kubo identity is already reserved');
  }
  final existingVideo = await db.query(
    'karaoke_video',
    columns: ['video_id'],
    where: 'video_id = ?',
    whereArgs: [videoId],
  );
  if (existingVideo.isNotEmpty) {
    throw StateError('Bahay Kubo video already belongs to a song');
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
      'original_title': 'Bahay Kubo - Karaoke HD Kantang Pambata',
      'description': 'Private YouTube Data API discovery and official TV IFrame review on 2026-11-20.',
      'channel_title': 'Ang Karaoke Kho',
      'thumbnail_url': null,
      'discovered_at_ms': recordedAt,
      'review_state': 'pending',
    });
  } else if (candidates.single['review_state'] != 'pending') {
    throw StateError('Bahay Kubo candidate already has a review decision');
  }
  final candidate = (await db.query(
    'discovery_candidate',
    where: 'video_id = ?',
    whereArgs: [videoId],
  )).single;
  await db.insert('song', {
    'id': songId,
    'song_number': 3,
    'title': 'Bahay Kubo',
    'artist': 'Traditional Filipino Folk Song',
    'language': 'Filipino',
    'created_at_ms': recordedAt,
    'retired_at_ms': null,
  });
  await db.insert('song_category', {
    'song_id': songId,
    'category_code': 'kids_family',
  });
  final eventId = await db.insert('verification_event', {
    'video_id': videoId,
    'song_id': songId,
    'decision': 'approved',
    'reviewer': 'Project owner',
    'reviewed_at_ms': recordedAt,
    'notes': 'Owner personally confirmed audible karaoke backing and readable timed lyrics in the paired official TV IFrame on 2026-11-20, then separately approved this exact ID as public song 0003. Event timestamp records database entry.',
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
