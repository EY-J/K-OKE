import 'package:sqflite/sqflite.dart';

/// Editorial data migration authorized by the project owner on 2026-11-18.
/// It adds one reviewed public video and leaves the silent candidate private.
Future<void> migrateCatalogToV2(DatabaseExecutor db) async {
  final reviewedAt = DateTime.utc(2026, 11, 18, 13, 13).millisecondsSinceEpoch;
  const songId = 'totoy-bibo-vhong-navarro';
  const approvedId = 'ki6GPleDNPg';
  const pendingId = 'zF0fItihuAo';

  final reserved = await db.query(
    'song',
    columns: ['id'],
    where: 'song_number = 1 OR id = ?',
    whereArgs: [songId],
  );
  if (reserved.isNotEmpty) {
    throw StateError('Song 0001 or Totoy Bibo identity is already reserved');
  }
  final existingVideo = await db.query(
    'karaoke_video',
    columns: ['video_id'],
    where: 'video_id = ?',
    whereArgs: [approvedId],
  );
  if (existingVideo.isNotEmpty) {
    throw StateError('Approved pilot video already belongs to a song');
  }

  for (final candidate in [
    (
      approvedId,
      'TOTOY BIBO - Vhong Navarro (Karaoke Version)',
      'Global KaraokeyTV',
      'Live Data API search and official TV IFrame review; owner confirmed karaoke backing, timed lyrics, picture and audio.',
    ),
    (
      pendingId,
      'Totoy Bibo KARAOKE | Vhong Navarro ⭐ BEST',
      'Harana Karaoke',
      'Live Data API search and official TV IFrame review; audio was not confirmed.',
    ),
  ]) {
    final existing = await db.query(
      'discovery_candidate',
      columns: ['review_state'],
      where: 'video_id = ?',
      whereArgs: [candidate.$1],
    );
    if (existing.isEmpty) {
      await db.insert('discovery_candidate', {
        'video_id': candidate.$1,
        'original_title': candidate.$2,
        'channel_title': candidate.$3,
        'description': candidate.$4,
        'thumbnail_url': null,
        'discovered_at_ms': reviewedAt,
        'review_state': 'pending',
      });
    } else if (existing.single['review_state'] != 'pending') {
      throw StateError('Pilot candidate was previously reviewed');
    }
  }

  await db.insert('song', {
    'id': songId,
    'song_number': 1,
    'title': 'Totoy Bibo',
    'artist': 'Vhong Navarro',
    'language': 'Filipino',
    'created_at_ms': reviewedAt,
    'retired_at_ms': null,
  });
  await db.insert('song_category', {'song_id': songId, 'category_code': 'opm'});
  final approvedCandidate = (await db.query(
    'discovery_candidate',
    where: 'video_id = ?',
    whereArgs: [approvedId],
  )).single;
  final eventId = await db.insert('verification_event', {
    'video_id': approvedId,
    'song_id': songId,
    'decision': 'approved',
    'reviewer': 'Project owner',
    'reviewed_at_ms': reviewedAt,
    'notes': 'Owner personally confirmed backing track, timed lyrics, picture, audio and TV IFrame embedding, then explicitly approved this exact ID as public song 0001 on 2026-11-18. Independent videos.list details remain untested.',
    'karaoke_content_confirmed': 1,
    'picture_confirmed': 1,
    'audio_confirmed': 1,
    'embedding_confirmed': 1,
  });
  await db.insert('karaoke_video', {
    'video_id': approvedId,
    'song_id': songId,
    'original_title': approvedCandidate['original_title'],
    'channel_title': approvedCandidate['channel_title'],
    'thumbnail_url': approvedCandidate['thumbnail_url'],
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
    whereArgs: [approvedId],
  );
}
