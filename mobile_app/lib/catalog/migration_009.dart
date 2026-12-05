import 'package:sqflite/sqflite.dart';

/// Replaces song 0002's mistyped, unavailable capital-O video ID with the
/// independently previewed and explicitly owner-approved zero-ID upload.
/// The former approval event and video row remain intact for audit history.
Future<void> migrateCatalogToV9(DatabaseExecutor db) async {
  const songId = 'zombie-the-cranberries';
  const videoId = 'aS2mCY0o12k';
  final songs = await db.query(
    'song',
    columns: ['song_number'],
    where: 'id = ? AND retired_at_ms IS NULL',
    whereArgs: [songId],
  );
  if (songs.length != 1 || songs.single['song_number'] != 2) {
    throw StateError('Existing Zombie song 0002 is required');
  }
  final former = await db.query(
    'karaoke_video',
    columns: ['available', 'approval_event_id'],
    where: 'video_id = ? AND song_id = ?',
    whereArgs: ['aS2mCYOo12k', songId],
  );
  if (former.length != 1 ||
      former.single['available'] != 0 ||
      former.single['approval_event_id'] == null) {
    throw StateError('Mistyped Zombie video must remain unavailable');
  }
  if ((await db.query(
    'karaoke_video',
    columns: ['video_id'],
    where: 'video_id = ?',
    whereArgs: [videoId],
  )).isNotEmpty) {
    throw StateError('Corrected Zombie video already belongs to a song');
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
      'description': 'Private YouTube Data API rediscovery and official TV IFrame review on 2026-11-20.',
      'channel_title': 'KaraokeyTV',
      'thumbnail_url': null,
      'discovered_at_ms': recordedAt,
      'review_state': 'pending',
    });
  } else if (candidates.single['review_state'] != 'pending') {
    throw StateError(
      'Corrected Zombie candidate already has a review decision',
    );
  }
  final candidate = (await db.query(
    'discovery_candidate',
    where: 'video_id = ?',
    whereArgs: [videoId],
  )).single;
  final eventId = await db.insert('verification_event', {
    'video_id': videoId,
    'song_id': songId,
    'decision': 'approved',
    'reviewer': 'Project owner',
    'reviewed_at_ms': recordedAt,
    'notes': 'Owner personally confirmed audible karaoke backing and readable timed lyrics for the exact zero-containing video ID in the paired official TV IFrame, then separately approved this ID as the playable replacement for existing song 0002 on 2026-11-20. The former capital-O ID remains unavailable and its approval event is retained. Event timestamp records database entry.',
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
