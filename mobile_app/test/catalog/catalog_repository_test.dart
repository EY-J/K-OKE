import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/catalog/catalog_database.dart';
import 'package:koke_mobile/catalog/catalog_models.dart';
import 'package:koke_mobile/catalog/catalog_repository.dart';
import 'package:koke_mobile/catalog/migration_001.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final _reviewTime = DateTime.utc(2026, 11, 18, 10);
final _discoveredAt = DateTime.utc(2026, 11, 18, 9);

CatalogSong _song(String id, int number) => CatalogSong(
  id: id,
  songNumber: number,
  title: 'Fixture Song $number',
  artist: 'Fixture Artist',
  language: 'English',
  createdAt: _discoveredAt,
);

DiscoveryCandidate _candidate(String id) => DiscoveryCandidate(
  videoId: id,
  originalTitle: 'Unreviewed fixture title',
  description: 'Metadata alone cannot prove karaoke',
  channelTitle: 'Fixture Channel',
  discoveredAt: _discoveredAt,
);

ApprovalEvidence _evidence({bool content = true}) => ApprovalEvidence(
  reviewer: 'Fixture reviewer',
  reviewedAt: _reviewTime,
  notes: 'Fixture-only human review record for database tests.',
  karaokeContentConfirmed: content,
  pictureConfirmed: true,
  audioConfirmed: true,
  embeddingConfirmed: true,
);

void main() {
  sqfliteFfiInit();
  late Database db;
  late CatalogRepository catalog;

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (database) async =>
            database.execute('PRAGMA foreign_keys = ON'),
        onCreate: (database, version) => migrateCatalogToV1(database),
      ),
    );
    catalog = CatalogRepository(db);
  });
  tearDown(() async => db.close());

  test(
    'migration 1 creates foreign keys, review tables and 11 categories',
    () async {
      expect(
        (await db.rawQuery('PRAGMA user_version')).single['user_version'],
        1,
      );
      expect(
        (await db.rawQuery('PRAGMA foreign_keys')).single['foreign_keys'],
        1,
      );
      final tables = (await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      )).map((row) => row['name']).toSet();
      expect(
        tables,
        containsAll([
          'song',
          'category',
          'song_category',
          'discovery_candidate',
          'karaoke_video',
          'verification_event',
        ]),
      );
      expect((await catalog.categories()).map((category) => category.label), [
        'OPM',
        'International',
        'Classics',
        'Love Songs',
        'Duets',
        'Pop',
        'Rock',
        '80s and 90s',
        'Christmas',
        'Worship',
        'Kids and Family',
      ]);
    },
  );

  test(
    'song number is unique, immutable, and reserved after retirement',
    () async {
      await catalog.addSong(_song('song-one', 101), ['opm']);
      await expectLater(
        catalog.addSong(_song('song-two', 101), ['pop']),
        throwsA(isA<DatabaseException>()),
      );
      await expectLater(
        db.rawUpdate('UPDATE song SET song_number = 102 WHERE id = ?', [
          'song-one',
        ]),
        throwsA(isA<DatabaseException>()),
      );
      await expectLater(
        db.delete('song', where: 'id = ?', whereArgs: ['song-one']),
        throwsA(isA<DatabaseException>()),
      );
      await catalog.retireSong('song-one', _reviewTime);
      await expectLater(
        catalog.addSong(_song('song-three', 101), ['rock']),
        throwsA(isA<DatabaseException>()),
      );
      expect((await db.query('song')).single['song_number'], 101);
      await expectLater(
        catalog.addSong(_song('bad-category', 103), ['not-a-category']),
        throwsA(isA<DatabaseException>()),
      );
      expect(
        await db.query('song', where: 'id = ?', whereArgs: ['bad-category']),
        isEmpty,
      );
    },
  );

  test(
    'private candidate is invisible and incomplete evidence cannot approve',
    () async {
      await catalog.addSong(_song('song-one', 101), ['opm']);
      await catalog.recordCandidate(_candidate('abcdefghijk'));
      expect(await catalog.searchApproved('', now: _reviewTime), isEmpty);
      expect(
        await catalog.approvedForVideoIds(['abcdefghijk'], now: _reviewTime),
        isEmpty,
      );
      await expectLater(
        catalog.approveCandidate(
          songId: 'song-one',
          videoId: 'abcdefghijk',
          type: KaraokeType.lyricsVideo,
          evidence: _evidence(content: false),
        ),
        throwsArgumentError,
      );
      expect(await catalog.verificationHistory('abcdefghijk'), isEmpty);
      expect(await db.query('karaoke_video'), isEmpty);
    },
  );

  test('new song number and approval commit atomically', () async {
    final song = _song('song-202', 202);
    await expectLater(
      catalog.approveCandidateWithNewSong(
        song: song,
        categoryCodes: ['opm'],
        videoId: 'abcdefghijk',
        type: KaraokeType.lyricsVideo,
        evidence: _evidence(),
      ),
      throwsStateError,
    );
    expect(await db.query('song', where: 'song_number = 202'), isEmpty);
    await catalog.recordCandidate(_candidate('abcdefghijk'));
    await catalog.approveCandidateWithNewSong(
      song: song,
      categoryCodes: ['opm'],
      videoId: 'abcdefghijk',
      type: KaraokeType.lyricsVideo,
      evidence: _evidence(),
    );
    expect((await catalog.songByNumber(202))?.title, 'Fixture Song 202');
    expect(
      (await catalog.searchApproved(
        'Fixture Song 202',
        now: _reviewTime,
      )).single.videoId,
      'abcdefghijk',
    );
    expect(
      (await catalog.approvedCategories(now: _reviewTime))
          .map((category) => category.code),
      ['opm'],
    );
    expect(await catalog.verificationHistory('abcdefghijk'), hasLength(1));
    await expectLater(
      catalog.approveCandidateWithNewSong(
        song: _song('another', 202),
        categoryCodes: ['pop'],
        videoId: 'mnopqrstuvw',
        type: KaraokeType.lyricsVideo,
        evidence: _evidence(),
      ),
      throwsA(isA<DatabaseException>()),
    );
  });

  test(
    'approval records evidence and exposes only the approved song',
    () async {
      await catalog.addSong(_song('song-one', 101), ['opm', 'love_songs']);
      await catalog.recordCandidate(_candidate('abcdefghijk'));
      await catalog.recordCandidate(_candidate('mnopqrstuvw'));
      await catalog.approveCandidate(
        songId: 'song-one',
        videoId: 'abcdefghijk',
        type: KaraokeType.lyricsVideo,
        evidence: _evidence(),
      );
      final visible = await catalog.approvedForVideoIds([
        'mnopqrstuvw',
        'abcdefghijk',
      ], now: _reviewTime);
      expect(visible.map((entry) => entry.videoId), ['abcdefghijk']);
      expect(visible.single.songNumber, 101);
      expect(visible.single.title, 'Fixture Song 101');
      expect(
        (await catalog.searchApproved(
          'Fixture',
          categoryCode: 'opm',
          now: _reviewTime,
        )),
        hasLength(1),
      );
      expect(
        (await catalog.searchApproved(
          'Fixture',
          categoryCode: 'rock',
          now: _reviewTime,
        )),
        isEmpty,
      );
      final history = await catalog.verificationHistory('abcdefghijk');
      expect(history, hasLength(1));
      expect(history.single.decision, VerificationDecision.approved);
      expect(history.single.audioConfirmed, isTrue);
      expect(history.single.pictureConfirmed, isTrue);
      expect(history.single.karaokeContentConfirmed, isTrue);
      expect(history.single.embeddingConfirmed, isTrue);
      await expectLater(
        db.rawUpdate(
          'UPDATE verification_event SET decision = ? WHERE id = ?',
          ['rejected', history.single.id],
        ),
        throwsA(isA<DatabaseException>()),
      );
    },
  );

  test('rejection and revocation never leak into public catalog', () async {
    await catalog.addSong(_song('song-one', 101), ['opm']);
    await catalog.recordCandidate(_candidate('abcdefghijk'));
    await catalog.recordCandidate(_candidate('mnopqrstuvw'));
    await catalog.rejectCandidate(
      videoId: 'mnopqrstuvw',
      reviewer: 'Fixture reviewer',
      notes: 'Not a karaoke recording.',
      reviewedAt: _reviewTime,
    );
    await expectLater(
      catalog.approveCandidate(
        songId: 'song-one',
        videoId: 'mnopqrstuvw',
        type: KaraokeType.lyricsVideo,
        evidence: _evidence(),
      ),
      throwsStateError,
    );
    await catalog.approveCandidate(
      songId: 'song-one',
      videoId: 'abcdefghijk',
      type: KaraokeType.lyricsVideo,
      evidence: _evidence(),
    );
    await catalog.revokeVideo(
      videoId: 'abcdefghijk',
      reviewer: 'Fixture reviewer',
      reason: 'Video no longer suitable.',
      reviewedAt: _reviewTime.add(const Duration(hours: 1)),
    );
    expect(await catalog.searchApproved('', now: _reviewTime), isEmpty);
    expect(
      (await catalog.verificationHistory('mnopqrstuvw')).single.decision,
      VerificationDecision.rejected,
    );
    expect(
      (await catalog.verificationHistory('abcdefghijk')).map((e) => e.decision),
      [VerificationDecision.approved, VerificationDecision.revoked],
    );
  });

  test(
    'database rejects an approved video without a matching approval event',
    () async {
      await catalog.addSong(_song('song-one', 101), ['opm']);
      final rejectedId = await db.insert('verification_event', {
        'video_id': 'abcdefghijk',
        'song_id': 'song-one',
        'decision': 'rejected',
        'reviewer': 'Fixture reviewer',
        'reviewed_at_ms': _reviewTime.millisecondsSinceEpoch,
        'notes': 'Rejected fixture',
        'karaoke_content_confirmed': 0,
        'picture_confirmed': 0,
        'audio_confirmed': 0,
        'embedding_confirmed': 0,
      });
      await expectLater(
        db.insert('karaoke_video', {
          'video_id': 'abcdefghijk',
          'song_id': 'song-one',
          'original_title': 'Fixture',
          'channel_title': 'Fixture Channel',
          'karaoke_type': 'lyrics_video',
          'verification_status': 'approved',
          'verified_at_ms': _reviewTime.millisecondsSinceEpoch,
          'metadata_checked_at_ms': _reviewTime.millisecondsSinceEpoch,
          'available': 1,
          'approval_event_id': rejectedId,
        }),
        throwsA(isA<DatabaseException>()),
      );
    },
  );

  test(
    'expired API metadata becomes unavailable without reusing a number',
    () async {
      await catalog.addSong(_song('song-one', 101), ['opm']);
      await catalog.recordCandidate(_candidate('abcdefghijk'));
      await catalog.approveCandidate(
        songId: 'song-one',
        videoId: 'abcdefghijk',
        type: KaraokeType.lyricsVideo,
        evidence: _evidence(),
      );
      final later = _reviewTime.add(const Duration(days: 31));
      expect(await catalog.searchApproved('', now: later), isEmpty);
      await catalog.expireStaleMetadata(now: later);
      expect(await db.query('discovery_candidate'), isEmpty);
      final video = (await db.query('karaoke_video')).single;
      expect(video['available'], 0);
      expect(video['channel_title'], isNull);
      expect(video['original_title'], isNull);
      expect((await db.query('song')).single['song_number'], 101);
    },
  );

  test('migration survives database close and reopen', () async {
    final directory = await Directory.systemTemp.createTemp(
      'koke-catalog-test-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}${Platform.pathSeparator}catalog.db';
    final first = await openCatalogDatabase(
      factory: databaseFactoryFfi,
      path: path,
    );
    await CatalogRepository(first)
        .addSong(_song('persistent', 902), ['classics']);
    await first.close();
    final reopened = await openCatalogDatabase(
      factory: databaseFactoryFfi,
      path: path,
    );
    expect(
      (await reopened.rawQuery('PRAGMA user_version')).single['user_version'],
      13,
    );
    expect(
      (await reopened.query(
        'song',
        orderBy: 'song_number',
      )).map((row) => row['song_number']),
      [1, 2, 3, 902],
    );
    await reopened.close();
  });
}
