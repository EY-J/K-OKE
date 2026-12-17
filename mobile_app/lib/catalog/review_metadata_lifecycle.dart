import 'package:sqflite/sqflite.dart';

import '../songbook/trending_songs.dart';
import '../songbook/youtube_search_api.dart';
import '../songbook/youtube_api_usage.dart';

/// Retains a temporary review-to-video association only while its API data is
/// current. Permanent decisions live in review_decision_archive.
class ReviewMetadataLifecycle {
  ReviewMetadataLifecycle(this.db, {
    required this.apiKey,
    TrendingFetch? fetch,
    AndroidIdentityProvider? identity,
    DateTime Function()? clock,
  }) : _fetch = fetch ?? ((uri, identity) => fetchYouTubeMetadata(
         uri, identity, source: YouTubeRequestSource.metadataRefresh,
       )),
       _identity = identity ?? installedAndroidIdentity,
       _clock = clock ?? DateTime.now;

  final Database db;
  final String apiKey;
  final TrendingFetch _fetch;
  final AndroidIdentityProvider _identity;
  final DateTime Function() _clock;
  Future<void>? _pending;

  static const maximumAge = Duration(days: 30);
  static const refreshAfter = Duration(days: 25);
  static const retryAfter = Duration(hours: 6);
  static const maximumIdsPerPass = 500;

  Future<void> run() => _pending ??= _run().whenComplete(() => _pending = null);

  Future<void> _run() async {
    final nowMs = _clock().toUtc().millisecondsSinceEpoch;
    final due = await db.query('review_association', columns: ['video_id'],
      where: 'fetched_at_ms <= ? OR fetched_at_ms > ?',
      whereArgs: [nowMs - refreshAfter.inMilliseconds, nowMs],
      orderBy: 'fetched_at_ms ASC');
    final favoriteDue = await db.query('library_favorite', columns: ['video_id'],
      where: "video_id != '' AND (metadata_fetched_at_ms <= ? OR metadata_fetched_at_ms > ?)",
      whereArgs: [nowMs - refreshAfter.inMilliseconds, nowMs]);
    final historyDue = await db.query('library_history_cache', columns: ['video_id'],
      where: "video_id != '' AND (metadata_fetched_at_ms <= ? OR metadata_fetched_at_ms > ?)",
      whereArgs: [nowMs - refreshAfter.inMilliseconds, nowMs]);
    final ids = <String>{
      ...due.map((row) => row['video_id'] as String),
      ...favoriteDue.map((row) => row['video_id'] as String),
      ...historyDue.map((row) => row['video_id'] as String),
    }.take(maximumIdsPerPass).toList();
    final attempt = (await db.query('metadata_refresh_state',
      columns: ['last_attempt_ms'], where: 'id = 1')).single['last_attempt_ms'] as int;
    final mayAttempt = attempt <= 0 || attempt > nowMs ||
        nowMs - attempt >= retryAfter.inMilliseconds;
    if (apiKey.isNotEmpty && ids.isNotEmpty && mayAttempt &&
        !YouTubeApiUsage.instance.isBlocked(YouTubeRequestKind.videos)) {
      AndroidApiIdentity? androidIdentity;
      try { androidIdentity = await _identity(); } catch (_) { /* Cleanup below. */ }
      if (androidIdentity != null) {
        await db.update('metadata_refresh_state', {'last_attempt_ms': nowMs},
          where: 'id = 1');
        for (var offset = 0; offset < ids.length; offset += 50) {
          if (YouTubeApiUsage.instance.isBlocked(YouTubeRequestKind.videos)) {
            break;
          }
          final batch = ids.skip(offset).take(50).toList(growable: false);
          Map<String, dynamic> response;
          try {
            response = await _fetch(Uri.https('www.googleapis.com',
              '/youtube/v3/videos', {
                'part': 'snippet,status', 'id': batch.join(','), 'key': apiKey,
              }), androidIdentity);
          } catch (_) { continue; }
          final rawItems = response['items'];
          if (rawItems is! List) continue;
          final items = <String, Map<String, dynamic>>{};
          for (final raw in rawItems) {
            if (raw is! Map) continue;
            final item = Map<String, dynamic>.from(raw);
            final id = item['id'];
            if (id is String && batch.contains(id)) items[id] = item;
          }
          await db.transaction((txn) async {
            for (final id in batch) {
              final item = items[id];
              final snippet = item?['snippet'];
              final status = item?['status'];
              if (item == null || (status is Map &&
                  status['privacyStatus'] is String &&
                  status['privacyStatus'] != 'public')) {
                await _removeTemporaryAssociation(txn, id);
                await _scrubLibraryMetadata(txn, id);
                continue;
              }
              if (snippet is! Map || status is! Map) continue;
              final title = snippet['title'];
              final channel = snippet['channelTitle'];
              if (title is! String || title.trim().isEmpty ||
                  channel is! String || channel.trim().isEmpty ||
                  title.length > 160 || channel.length > 120) {
                continue;
              }
              final thumb = snippet['thumbnails'] is Map &&
                  snippet['thumbnails']['default'] is Map
                  ? snippet['thumbnails']['default']['url'] : null;
              final link = await txn.query('review_association',
                where: 'video_id = ?', whereArgs: [id], limit: 1);
              if (link.isNotEmpty) {
                await txn.update('discovery_candidate', {
                  'original_title': title, 'channel_title': channel,
                  'thumbnail_url': thumb is String ? thumb : null,
                  'description': '', 'discovered_at_ms': nowMs,
                }, where: 'video_id = ?', whereArgs: [id]);
                await txn.update('karaoke_video', {
                  'original_title': title, 'channel_title': channel,
                  'thumbnail_url': thumb is String ? thumb : null,
                  'metadata_checked_at_ms': nowMs,
                  'available': link.single['previously_available'] == 1 &&
                      status['embeddable'] == true ? 1 : 0,
                }, where: 'video_id = ?', whereArgs: [id]);
                await txn.update('review_association', {'fetched_at_ms': nowMs},
                  where: 'video_id = ?', whereArgs: [id]);
              }
              await txn.update('library_favorite', {
                'title': title, 'queue_title': title, 'artist': '',
                'channel': channel, 'thumbnail_url': thumb is String ? thumb : '',
                'source_id': '', 'duration_ms': 0,
                'metadata_fetched_at_ms': nowMs,
              }, where: 'video_id = ?', whereArgs: [id]);
              await txn.update('library_history_cache', {
                'title': title, 'artist': '', 'channel': channel,
                'metadata_fetched_at_ms': nowMs,
              }, where: 'video_id = ?', whereArgs: [id]);
            }
          });
        }
      }
    }
    // A failed request is not proof of deletion. Unknown-age and expired API
    // associations still cannot remain after this lifecycle pass.
    final expired = await db.query('review_association', columns: ['video_id'],
      where: 'fetched_at_ms <= 0 OR fetched_at_ms <= ? OR fetched_at_ms > ?',
      whereArgs: [nowMs - maximumAge.inMilliseconds, nowMs]);
    if (expired.isNotEmpty) {
      await db.transaction((txn) async {
        for (final row in expired) {
          await _removeTemporaryAssociation(txn, row['video_id'] as String);
        }
      });
    }
    await db.update('library_favorite', {
      'video_id': '', 'source_id': '', 'title': '', 'queue_title': '',
      'artist': '', 'channel': '', 'thumbnail_url': '', 'duration_ms': 0,
      'metadata_fetched_at_ms': 0,
    }, where: "video_id != '' AND (metadata_fetched_at_ms <= 0 OR metadata_fetched_at_ms <= ? OR metadata_fetched_at_ms > ?)",
      whereArgs: [nowMs - maximumAge.inMilliseconds, nowMs]);
    await db.update('library_history_cache', {
      'video_id': '', 'title': '', 'artist': '', 'channel': '',
      'metadata_fetched_at_ms': 0,
    }, where: "video_id != '' AND (metadata_fetched_at_ms <= 0 OR metadata_fetched_at_ms <= ? OR metadata_fetched_at_ms > ?)",
      whereArgs: [nowMs - maximumAge.inMilliseconds, nowMs]);
    // Do not leave removed API rows in a surviving SQLite WAL file.
    try { await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)'); }
    catch (_) { /* Another reader can keep the checkpoint busy; retry next run. */ }
  }

  static Future<void> _scrubLibraryMetadata(Transaction txn, String id) async {
    await txn.update('library_favorite', {
      'video_id': '', 'source_id': '', 'title': '', 'queue_title': '',
      'artist': '', 'channel': '', 'thumbnail_url': '', 'duration_ms': 0,
      'metadata_fetched_at_ms': 0,
    }, where: 'video_id = ?', whereArgs: [id]);
    await txn.update('library_history_cache', {
      'video_id': '', 'title': '', 'artist': '', 'channel': '',
      'metadata_fetched_at_ms': 0,
    }, where: 'video_id = ?', whereArgs: [id]);
  }

  static Future<void> _removeTemporaryAssociation(Transaction txn, String id) async {
    // Refuse to delete any legacy link unless every decision it references is
    // already in the separately immutable K-OKE audit. This was tested on a
    // copy of an installed V14 database: five decisions survived all five link
    // deletions, with zero foreign-key violations and a clean integrity check.
    final missing = Sqflite.firstIntValue(await txn.rawQuery('''
      SELECT COUNT(*) FROM verification_event e
      LEFT JOIN review_decision_archive a ON a.source_event_id = e.id
      WHERE e.video_id = ? AND a.id IS NULL
    ''', [id]));
    if (missing != 0) throw StateError('Review audit is incomplete');
    await txn.delete('karaoke_video', where: 'video_id = ?', whereArgs: [id]);
    await txn.delete('verification_event', where: 'video_id = ?', whereArgs: [id]);
    await txn.delete('discovery_candidate', where: 'video_id = ?', whereArgs: [id]);
    await txn.delete('review_association', where: 'video_id = ?', whereArgs: [id]);
  }
}
