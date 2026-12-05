import 'package:sqflite/sqflite.dart';

import 'catalog_models.dart';

/// The surface that public UI and playback code may use. Review data is absent.
abstract class ApprovedCatalogAccess {
  /// Editorial rejections, revocations, and known unavailable uploads must
  /// not reappear through the automatically filtered public path.
  Future<Set<String>> excludedAutomaticVideoIds(Iterable<String> ids);

  Future<List<CatalogCategory>> approvedCategories({DateTime? now});

  Future<List<ApprovedCatalogEntry>> approvedForVideoIds(
    Iterable<String> videoIds, {
    DateTime? now,
  });

  Future<ApprovedCatalogEntry?> eligibleVideo(
    String songId,
    String videoId, {
    DateTime? now,
  });

  Future<List<ApprovedCatalogEntry>> searchApproved(
    String query, {
    String? categoryCode,
    DateTime? now,
  });
}

/// Used only if opening SQLite fails; it never exposes candidates or songs.
class EmptyCatalogAccess implements ApprovedCatalogAccess {
  const EmptyCatalogAccess();

  @override
  Future<Set<String>> excludedAutomaticVideoIds(Iterable<String> ids) async =>
      throw StateError(
        'Catalog unavailable; editorial exclusions cannot be checked',
      );

  @override
  Future<List<CatalogCategory>> approvedCategories({DateTime? now}) async =>
      const [];

  @override
  Future<List<ApprovedCatalogEntry>> approvedForVideoIds(
    Iterable<String> videoIds, {
    DateTime? now,
  }) async => const [];

  @override
  Future<ApprovedCatalogEntry?> eligibleVideo(
    String songId,
    String videoId, {
    DateTime? now,
  }) async => null;

  @override
  Future<List<ApprovedCatalogEntry>> searchApproved(
    String query, {
    String? categoryCode,
    DateTime? now,
  }) async => const [];
}

/// Phone-owned catalog. Review methods are never passed to public widgets.
class CatalogRepository implements ApprovedCatalogAccess {
  CatalogRepository(this.database);

  final Database database;

  @override
  Future<Set<String>> excludedAutomaticVideoIds(Iterable<String> ids) async {
    final unique = ids.toSet().toList();
    if (unique.isEmpty) return const {};
    final marks = List.filled(unique.length, '?').join(',');
    final rows = await database.rawQuery(
      '''
      SELECT video_id FROM discovery_candidate
      WHERE video_id IN ($marks) AND review_state IN ('rejected', 'revoked')
      UNION
      SELECT video_id FROM karaoke_video
      WHERE video_id IN ($marks)
        AND (verification_status = 'revoked' OR available = 0)
    ''',
      [...unique, ...unique],
    );
    return rows.map((row) => row['video_id'] as String).toSet();
  }

  static const metadataLifetime = Duration(days: 30);

  @override
  Future<List<CatalogCategory>> approvedCategories({DateTime? now}) async {
    final cutoff = _ms(
      (now ?? DateTime.now()).toUtc().subtract(metadataLifetime),
    );
    final rows = await database.rawQuery(
      '''
      SELECT c.code, c.label, c.display_order
      FROM category c JOIN song_category sc ON sc.category_code = c.code
      JOIN song s ON s.id = sc.song_id
      JOIN karaoke_video v ON v.song_id = s.id
      WHERE s.retired_at_ms IS NULL AND v.verification_status = 'approved'
        AND v.available = 1 AND v.original_title IS NOT NULL
        AND v.channel_title IS NOT NULL AND v.metadata_checked_at_ms >= ?
      GROUP BY c.code, c.label, c.display_order
      ORDER BY c.display_order
    ''',
      [cutoff],
    );
    return [
      for (final row in rows)
        CatalogCategory(
          row['code'] as String,
          row['label'] as String,
          row['display_order'] as int,
        ),
    ];
  }

  static int _ms(DateTime value) => value.toUtc().millisecondsSinceEpoch;

  static String _typeCode(KaraokeType type) => switch (type) {
    KaraokeType.lyricsVideo => 'lyrics_video',
    KaraokeType.minusOne => 'minus_one',
    KaraokeType.instrumentalBacking => 'instrumental_backing',
  };

  static KaraokeType _typeFromCode(String code) => switch (code) {
    'lyrics_video' => KaraokeType.lyricsVideo,
    'minus_one' => KaraokeType.minusOne,
    'instrumental_backing' => KaraokeType.instrumentalBacking,
    _ => throw StateError('Unknown karaoke type'),
  };

  Future<List<CatalogCategory>> categories() async {
    final rows = await database.query('category', orderBy: 'display_order');
    return [
      for (final row in rows)
        CatalogCategory(
          row['code'] as String,
          row['label'] as String,
          row['display_order'] as int,
        ),
    ];
  }

  Future<void> addSong(CatalogSong song, Iterable<String> categoryCodes) async {
    final codes = categoryCodes.toSet();
    _validateSong(song, codes);
    await database.transaction((txn) => _insertSong(txn, song, codes));
  }

  static void _validateSong(CatalogSong song, Set<String> codes) {
    if (song.id.trim().isEmpty ||
        song.songNumber <= 0 ||
        song.title.trim().isEmpty ||
        song.artist.trim().isEmpty ||
        song.language.trim().isEmpty ||
        codes.isEmpty) {
      throw ArgumentError('Song needs identity, metadata and a category');
    }
  }

  static Future<void> _insertSong(
    DatabaseExecutor txn,
    CatalogSong song,
    Set<String> codes,
  ) async {
    await txn.insert('song', {
      'id': song.id,
      'song_number': song.songNumber,
      'title': song.title,
      'artist': song.artist,
      'language': song.language,
      'created_at_ms': _ms(song.createdAt),
      'retired_at_ms': song.retiredAt == null ? null : _ms(song.retiredAt!),
    });
    for (final code in codes) {
      await txn.insert('song_category', {
        'song_id': song.id,
        'category_code': code,
      });
    }
  }

  Future<CatalogSong?> songByNumber(int number) async {
    final rows = await database.query(
      'song',
      where: 'song_number = ? AND retired_at_ms IS NULL',
      whereArgs: [number],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    return CatalogSong(
      id: row['id'] as String,
      songNumber: row['song_number'] as int,
      title: row['title'] as String,
      artist: row['artist'] as String,
      language: row['language'] as String,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        row['created_at_ms'] as int,
        isUtc: true,
      ),
    );
  }

  Future<void> retireSong(String songId, DateTime when) async {
    final changed = await database.update(
      'song',
      {'retired_at_ms': _ms(when)},
      where: 'id = ? AND retired_at_ms IS NULL',
      whereArgs: [songId],
    );
    if (changed != 1) throw StateError('Song is missing or already retired');
  }

  /// Records a search hit privately. It never approves or reopens a reviewed ID.
  Future<void> recordCandidate(DiscoveryCandidate candidate) async {
    candidate.validate();
    await database.transaction((txn) async {
      final existing = await txn.query(
        'discovery_candidate',
        columns: ['review_state'],
        where: 'video_id = ?',
        whereArgs: [candidate.videoId],
      );
      final values = {
        'original_title': candidate.originalTitle,
        'description': candidate.description,
        'channel_title': candidate.channelTitle,
        'thumbnail_url': candidate.thumbnailUrl,
        'discovered_at_ms': _ms(candidate.discoveredAt),
      };
      if (existing.isEmpty) {
        await txn.insert('discovery_candidate', {
          'video_id': candidate.videoId,
          ...values,
          'review_state': 'pending',
        });
      } else if (existing.single['review_state'] == 'pending') {
        await txn.update(
          'discovery_candidate',
          values,
          where: 'video_id = ?',
          whereArgs: [candidate.videoId],
        );
      }
    });
  }

  Future<void> rejectCandidate({
    required String videoId,
    required String reviewer,
    required String notes,
    required DateTime reviewedAt,
  }) async {
    if (reviewer.trim().isEmpty || notes.trim().isEmpty) {
      throw ArgumentError('Rejection needs a reviewer and reason');
    }
    await database.transaction((txn) async {
      final candidate = await txn.query(
        'discovery_candidate',
        columns: ['review_state'],
        where: 'video_id = ?',
        whereArgs: [videoId],
      );
      if (candidate.isEmpty || candidate.single['review_state'] != 'pending') {
        throw StateError('Only a pending candidate can be rejected');
      }
      await txn.insert('verification_event', {
        'video_id': videoId,
        'song_id': null,
        'decision': 'rejected',
        'reviewer': reviewer,
        'reviewed_at_ms': _ms(reviewedAt),
        'notes': notes,
        'karaoke_content_confirmed': 0,
        'picture_confirmed': 0,
        'audio_confirmed': 0,
        'embedding_confirmed': 0,
      });
      await txn.update(
        'discovery_candidate',
        {'review_state': 'rejected'},
        where: 'video_id = ?',
        whereArgs: [videoId],
      );
    });
  }

  /// Explicit reviewer decision; search text and API metadata cannot call this.
  Future<void> approveCandidate({
    required String songId,
    required String videoId,
    required KaraokeType type,
    required ApprovalEvidence evidence,
  }) async {
    evidence.validate();
    await database.transaction(
      (txn) => _approveInTransaction(
        txn,
        songId: songId,
        videoId: videoId,
        type: type,
        evidence: evidence,
      ),
    );
  }

  /// Song number and approval commit together; a failed review cannot reserve
  /// a number or leave a public song without an approved video.
  Future<void> approveCandidateWithNewSong({
    required CatalogSong song,
    required Iterable<String> categoryCodes,
    required String videoId,
    required KaraokeType type,
    required ApprovalEvidence evidence,
  }) async {
    final codes = categoryCodes.toSet();
    _validateSong(song, codes);
    evidence.validate();
    await database.transaction((txn) async {
      await _insertSong(txn, song, codes);
      await _approveInTransaction(
        txn,
        songId: song.id,
        videoId: videoId,
        type: type,
        evidence: evidence,
      );
    });
  }

  Future<void> _approveInTransaction(
    DatabaseExecutor txn, {
    required String songId,
    required String videoId,
    required KaraokeType type,
    required ApprovalEvidence evidence,
  }) async {
    final candidates = await txn.query(
      'discovery_candidate',
      where: 'video_id = ? AND review_state = ?',
      whereArgs: [videoId, 'pending'],
    );
    if (candidates.isEmpty) throw StateError('Pending candidate required');
    final songs = await txn.rawQuery(
      '''
        SELECT 1 FROM song s WHERE s.id = ? AND s.retired_at_ms IS NULL
          AND EXISTS (SELECT 1 FROM song_category sc WHERE sc.song_id = s.id)
      ''',
      [songId],
    );
    if (songs.isEmpty) throw StateError('Active categorized song required');
    final candidate = candidates.single;
    final reviewMs = _ms(evidence.reviewedAt);
    final discoveredMs = candidate['discovered_at_ms'] as int;
    if (discoveredMs > reviewMs ||
        reviewMs - discoveredMs > metadataLifetime.inMilliseconds) {
      throw StateError('Refresh candidate metadata before approval');
    }
    final eventId = await txn.insert('verification_event', {
      'video_id': videoId,
      'song_id': songId,
      'decision': 'approved',
      'reviewer': evidence.reviewer,
      'reviewed_at_ms': reviewMs,
      'notes': evidence.notes,
      'karaoke_content_confirmed': 1,
      'picture_confirmed': 1,
      'audio_confirmed': 1,
      'embedding_confirmed': 1,
    });
    await txn.insert('karaoke_video', {
      'video_id': videoId,
      'song_id': songId,
      'original_title': candidate['original_title'],
      'channel_title': candidate['channel_title'],
      'thumbnail_url': candidate['thumbnail_url'],
      'karaoke_type': _typeCode(type),
      'verification_status': 'approved',
      'verified_at_ms': reviewMs,
      'metadata_checked_at_ms': discoveredMs,
      'available': 1,
      'approval_event_id': eventId,
    });
    await txn.update(
      'discovery_candidate',
      {'review_state': 'approved'},
      where: 'video_id = ?',
      whereArgs: [videoId],
    );
  }

  Future<void> revokeVideo({
    required String videoId,
    required String reviewer,
    required String reason,
    required DateTime reviewedAt,
  }) async {
    if (reviewer.trim().isEmpty || reason.trim().isEmpty) {
      throw ArgumentError('Revocation needs a reviewer and reason');
    }
    await database.transaction((txn) async {
      final video = await txn.query(
        'karaoke_video',
        columns: ['song_id'],
        where: 'video_id = ? AND verification_status = ?',
        whereArgs: [videoId, 'approved'],
      );
      if (video.isEmpty) throw StateError('Approved video required');
      await txn.insert('verification_event', {
        'video_id': videoId,
        'song_id': video.single['song_id'],
        'decision': 'revoked',
        'reviewer': reviewer,
        'reviewed_at_ms': _ms(reviewedAt),
        'notes': reason,
        'karaoke_content_confirmed': 0,
        'picture_confirmed': 0,
        'audio_confirmed': 0,
        'embedding_confirmed': 0,
      });
      await txn.update(
        'karaoke_video',
        {'verification_status': 'revoked', 'available': 0},
        where: 'video_id = ?',
        whereArgs: [videoId],
      );
      await txn.update(
        'discovery_candidate',
        {'review_state': 'revoked'},
        where: 'video_id = ?',
        whereArgs: [videoId],
      );
    });
  }

  /// Deletes stale candidate API data and clears stale approved metadata.
  Future<void> expireStaleMetadata({DateTime? now}) async {
    final cutoff = _ms(
      (now ?? DateTime.now()).toUtc().subtract(metadataLifetime),
    );
    await database.transaction((txn) async {
      await txn.delete(
        'discovery_candidate',
        where: 'discovered_at_ms < ?',
        whereArgs: [cutoff],
      );
      await txn.update(
        'karaoke_video',
        {
          'original_title': null,
          'channel_title': null,
          'thumbnail_url': null,
          'available': 0,
        },
        where: 'metadata_checked_at_ms < ?',
        whereArgs: [cutoff],
      );
    });
  }

  Future<List<VerificationEvent>> verificationHistory(String videoId) async {
    final rows = await database.query(
      'verification_event',
      where: 'video_id = ?',
      whereArgs: [videoId],
      orderBy: 'id',
    );
    return [
      for (final row in rows)
        VerificationEvent(
          id: row['id'] as int,
          videoId: row['video_id'] as String,
          songId: row['song_id'] as String?,
          decision: VerificationDecision.values.byName(
            row['decision'] as String,
          ),
          reviewer: row['reviewer'] as String,
          reviewedAt: DateTime.fromMillisecondsSinceEpoch(
            row['reviewed_at_ms'] as int,
            isUtc: true,
          ),
          notes: row['notes'] as String,
          karaokeContentConfirmed: row['karaoke_content_confirmed'] == 1,
          pictureConfirmed: row['picture_confirmed'] == 1,
          audioConfirmed: row['audio_confirmed'] == 1,
          embeddingConfirmed: row['embedding_confirmed'] == 1,
        ),
    ];
  }

  static const _publicSelect = '''
    SELECT s.id AS song_id, s.song_number, s.title, s.artist, s.language,
      v.video_id, v.original_title, v.channel_title, v.thumbnail_url,
      v.karaoke_type, v.verified_at_ms
    FROM song s JOIN karaoke_video v ON v.song_id = s.id
    WHERE s.retired_at_ms IS NULL AND v.verification_status = 'approved'
      AND v.available = 1 AND v.original_title IS NOT NULL
      AND v.channel_title IS NOT NULL AND v.metadata_checked_at_ms >= ?
      AND EXISTS (SELECT 1 FROM song_category sc WHERE sc.song_id = s.id)
  ''';

  Future<List<ApprovedCatalogEntry>> _publicQuery(
    String extraWhere,
    List<Object?> extraArgs, {
    DateTime? now,
    int limit = 100,
  }) async {
    final cutoff = _ms(
      (now ?? DateTime.now()).toUtc().subtract(metadataLifetime),
    );
    final rows = await database.rawQuery(
      '$_publicSelect $extraWhere ORDER BY s.song_number, v.verified_at_ms DESC LIMIT ?',
      [cutoff, ...extraArgs, limit],
    );
    return [
      for (final row in rows)
        ApprovedCatalogEntry(
          songId: row['song_id'] as String,
          songNumber: row['song_number'] as int,
          title: row['title'] as String,
          artist: row['artist'] as String,
          language: row['language'] as String,
          videoId: row['video_id'] as String,
          originalTitle: row['original_title'] as String,
          channelTitle: row['channel_title'] as String,
          thumbnailUrl: row['thumbnail_url'] as String?,
          karaokeType: _typeFromCode(row['karaoke_type'] as String),
          verifiedAt: DateTime.fromMillisecondsSinceEpoch(
            row['verified_at_ms'] as int,
            isUtc: true,
          ),
        ),
    ];
  }

  @override
  Future<List<ApprovedCatalogEntry>> approvedForVideoIds(
    Iterable<String> videoIds, {
    DateTime? now,
  }) async {
    final ids = videoIds.toSet().toList();
    if (ids.isEmpty) return const [];
    final placeholders = List.filled(ids.length, '?').join(',');
    final found = await _publicQuery(
      'AND v.video_id IN ($placeholders)',
      ids,
      now: now,
      limit: ids.length,
    );
    final byId = {for (final entry in found) entry.videoId: entry};
    return ids.map((id) => byId[id]).whereType<ApprovedCatalogEntry>().toList();
  }

  @override
  Future<ApprovedCatalogEntry?> eligibleVideo(
    String songId,
    String videoId, {
    DateTime? now,
  }) async {
    final entries = await _publicQuery(
      'AND s.id = ? AND v.video_id = ?',
      [songId, videoId],
      now: now,
      limit: 1,
    );
    return entries.firstOrNull;
  }

  @override
  Future<List<ApprovedCatalogEntry>> searchApproved(
    String query, {
    String? categoryCode,
    DateTime? now,
  }) {
    final term = '%${query.trim()}%';
    final categoryClause = categoryCode == null
        ? ''
        : 'AND EXISTS (SELECT 1 FROM song_category sc WHERE sc.song_id = s.id AND sc.category_code = ?)';
    final arguments = <Object?>[term, term, term];
    if (categoryCode != null) arguments.add(categoryCode);
    return _publicQuery(
      'AND (s.title LIKE ? OR s.artist LIKE ? OR CAST(s.song_number AS TEXT) LIKE ?) $categoryClause',
      arguments,
      now: now,
      limit: 50,
    );
  }
}
