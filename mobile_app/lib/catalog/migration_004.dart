import 'package:sqflite/sqflite.dart';

/// Owner-approved replacement for song 0001 after audible TV review.
/// The original Global video and its approval event remain recorded but
/// unavailable following its IFrame error 150.
Future<void> migrateCatalogToV4(DatabaseExecutor db) async {
  const songId = 'totoy-bibo-vhong-navarro';
  const videoId = 'zF0fItihuAo';
  final reviewedAt = DateTime.utc(2026, 11, 18, 14, 7).millisecondsSinceEpoch;

  final songs = await db.query(
    'song',
    columns: ['song_number'],
    where: 'id = ? AND retired_at_ms IS NULL',
    whereArgs: [songId],
  );
  if (songs.length != 1 || songs.single['song_number'] != 1) {
    throw StateError('Existing Totoy Bibo song 0001 is required');
  }
  final previous = await db.query(
    'karaoke_video',
    columns: ['available'],
    where: 'video_id = ?',
    whereArgs: ['ki6GPleDNPg'],
  );
  if (previous.length != 1 || previous.single['available'] != 0) {
    throw StateError('Failed Global video must remain unavailable');
  }
  final candidates = await db.query(
    'discovery_candidate',
    where: 'video_id = ?',
    whereArgs: [videoId],
  );
  if (candidates.length != 1 ||
      candidates.single['review_state'] != 'pending') {
    throw StateError('Private pending Harana candidate is required');
  }
  final candidate = candidates.single;
  final eventId = await db.insert('verification_event', {
    'video_id': videoId,
    'song_id': songId,
    'decision': 'approved',
    'reviewer': 'Project owner',
    'reviewed_at_ms': reviewedAt,
    'notes': 'Owner personally confirmed audible karaoke backing, visible timed lyrics and picture in the paired official TV IFrame after an audible test-tone control, then explicitly approved this exact video for existing song 0001 on 2026-11-18. TV play, pause, seek and resume passed. Independent videos.list details remain untested.',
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
    'verified_at_ms': reviewedAt,
    'metadata_checked_at_ms': reviewedAt,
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
