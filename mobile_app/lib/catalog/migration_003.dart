import 'package:sqflite/sqflite.dart';

/// The first post-approval TV load returned YouTube IFrame error 150 twice.
/// Keep the owner's approval and song number, but fail closed for playback.
Future<void> migrateCatalogToV3(DatabaseExecutor db) async {
  await db.update(
    'karaoke_video',
    {'available': 0},
    where: 'video_id = ? AND verification_status = ?',
    whereArgs: ['ki6GPleDNPg', 'approved'],
  );
}
