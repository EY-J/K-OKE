import 'package:sqflite/sqflite.dart';

/// Two public TV IFrame loads returned error 150 on 2026-11-20. Preserve the
/// owner's approval and permanent number, but stop offering this video until
/// an authorized, working playback route or an approved replacement exists.
Future<void> migrateCatalogToV7(DatabaseExecutor db) async {
  const songId = 'zombie-the-cranberries';
  const videoId = 'aS2mCYOo12k';
  final songs = await db.query(
    'song',
    columns: ['song_number'],
    where: 'id = ? AND retired_at_ms IS NULL',
    whereArgs: [songId],
  );
  if (songs.length != 1 || songs.single['song_number'] != 2) {
    throw StateError('Approved Zombie song 0002 is required');
  }
  final videos = await db.query(
    'karaoke_video',
    columns: ['verification_status', 'approval_event_id'],
    where: 'video_id = ? AND song_id = ?',
    whereArgs: [videoId, songId],
  );
  if (videos.length != 1 ||
      videos.single['verification_status'] != 'approved' ||
      videos.single['approval_event_id'] == null) {
    throw StateError('Existing Zombie approval history is required');
  }
  await db.update(
    'karaoke_video',
    {'available': 0},
    where: 'video_id = ? AND song_id = ?',
    whereArgs: [videoId, songId],
  );
}
