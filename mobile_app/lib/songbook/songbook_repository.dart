import 'dart:convert';

import 'package:flutter/foundation.dart' show compute, debugPrint, kDebugMode;
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import '../catalog/catalog_database.dart';

const songbookAssetPath = 'assets/songbook/koke-songbook-v7.json';
const songbookPageSize = 50;
const _songbookVersion = 'koke-songbook-v7';
// Keep the original import key so the expanded catalog supersedes Volume 59.
const _songbookVolume = 'Platinum Karaoke P-Series Volume 59';
const _songbookReferences = 52610;
const _songbookSongs = 52601;
const _basePages = 78;
const _extendedBatch = 'koke-02a-karaoke-extended';

/// Debug-only Songbook diagnostics. Callers supply metadata, never search text.
void songbookDebug(String event) {
  if (kDebugMode) debugPrint('KOKE_SONGBOOK $event');
}

void songbookDebugFailure(String stage, Object error, StackTrace stack) {
  if (!kDebugMode) return;
  // SQLite errors can include bound data, and decoding errors can include a
  // source excerpt. Emit only known error descriptions and Dart stack frames.
  final detail = error.toString();
  final safeMessage = switch (detail) {
    _ when detail.contains('Unable to load asset') => 'Unable to load asset',
    _ when detail.contains('Incomplete songbook asset') =>
      'Incomplete songbook asset',
    _ when detail.contains('Songbook counts do not agree') =>
      'Songbook counts do not agree',
    _ when detail.contains('Songbook import counts do not agree') =>
      'Songbook import counts do not agree',
    _ when detail.contains('Invalid songbook song') => 'Invalid songbook song',
    _ when detail.contains('Invalid songbook source reference') =>
      'Invalid songbook source reference',
    _ when detail.contains('Missing Volume 59 PDF page') =>
      'Missing Volume 59 PDF page',
    _
        when detail.contains('SQLITE_BUSY') ||
            detail.contains('database is locked') =>
      'SQLite database busy or locked',
    _ when detail.contains('UNIQUE constraint failed') =>
      'SQLite unique constraint violation',
    _ when detail.contains('FOREIGN KEY constraint failed') =>
      'SQLite foreign key violation',
    _
        when detail.contains('no such table') ||
            detail.contains('no such column') =>
      'SQLite table or column missing',
    _ when detail.contains('database_closed') => 'SQLite database is closed',
    _ when detail.contains('Illegal argument in isolate message') =>
      'Illegal argument in isolate message',
    _ when error is FormatException => 'Invalid catalog JSON or metadata',
    _ when error is TypeError => 'Unexpected catalog or query field type',
    _ => 'Message omitted',
  };
  songbookDebug(
    'failure stage=$stage type=${error.runtimeType} message=$safeMessage',
  );
  for (final frame
      in stack
          .toString()
          .split('\n')
          .where((line) => line.startsWith('#'))
          .take(14)) {
    songbookDebug(frame);
  }
}

final _platinumNumber = RegExp(r'^\d{4,5}$');
final _kokeNumber = RegExp(r'^[1-9]\d{5}$');
final _numberFragment = RegExp(r'^\d+$');
final _offlineSearchSeparators = RegExp(
  r'[^\p{L}\p{N}\p{M}\u00c0-\u024f\s]',
  unicode: true,
);

String _normalizeOfflineSearch(String value) => value
    .toLowerCase()
    .replaceAll(_offlineSearchSeparators, ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();
const songbookOpmCategories = <String>['OPM', 'Visayan', 'Ilocano'];

const songbookCategories = <String>[
  'All',
  'OPM',
  'International',
  'Visayan',
  'Ilocano',
  'Needs review',
];

String normalizeSongbookText(String input) => input
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9\u00c0-\u024f\s]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class SongbookEntry {
  const SongbookEntry({
    required this.id,
    required this.originalNumber,
    required this.title,
    required this.artist,
    required this.category,
    required this.sourcePage,
    this.sourceNumbers = const [],
  });
  final String id;
  final String originalNumber;
  final String title;
  final String artist;
  final String category;
  final int sourcePage;
  final List<String> sourceNumbers;

  factory SongbookEntry.fromRow(Map<String, Object?> row) => SongbookEntry(
    id: row['id'] as String,
    originalNumber: row['original_number'] as String,
    title: row['title'] as String,
    artist: row['artist'] as String,
    category: row['category'] as String,
    sourcePage: row['source_page'] as int,
    sourceNumbers: (row['source_numbers'] as String).split(','),
  );
}

String songbookKaraokeSearchText(SongbookEntry entry) {
  final searchArtist = entry.artist == 'Eraser Heads'
      ? 'Eraserheads'
      : entry.artist;
  return '${entry.title} $searchArtist'.trim();
}

abstract class SongbookReader {
  Future<List<SongbookEntry>> browse({
    required String category,
    String letter,
    String query,
    int page,
  });
  Future<void> close();
}

class SongbookRepository implements SongbookReader {
  SongbookRepository(this.db, {this.closeOnDispose = true});
  final Database db;
  final bool closeOnDispose;

  static Future<void>? _defaultImport;

  static Future<SongbookRepository> open({
    DatabaseFactory? factory,
    String? path,
    Future<String> Function()? loadAsset,
    bool? closeOnDispose,
  }) async {
    // Production Songbook and Favorites share sqflite's one catalog handle.
    // A Songbook screen borrows it; closing that screen must not close Favorites.
    final ownsConnection = closeOnDispose ?? (factory != null || path != null);
    Database? opened;
    var stage = 'open-database';
    try {
      songbookDebug(
        'open asset=$songbookAssetPath expected-version=$_songbookVersion',
      );
      final db = opened = await openCatalogDatabase(
        factory: factory,
        path: path,
      );
      if (kDebugMode) songbookDebug('database schema=${await db.getVersion()}');
      final repository = SongbookRepository(db, closeOnDispose: ownsConnection);
      Future<void> loadIfNeeded() async {
        stage = 'catalog-check';
        if (await repository._hasCurrentImport(db)) return;
        stage = 'load-asset';
        // Retry reads the bundle again after a failed load.
        final asset =
            await (loadAsset ??
                () => rootBundle.loadString(songbookAssetPath, cache: false))();
        songbookDebug('asset-loaded characters=${asset.length}');
        stage = 'import';
        await repository.importAsset(asset);
      }

      if (factory == null && path == null && loadAsset == null) {
        // Discover and the Songbook modal share the default database. Let them
        // share one pending asset decode and import during a catalog update.
        final incoming = _defaultImport;
        if (incoming == null) {
          final operation = _defaultImport = loadIfNeeded();
          try {
            await operation;
          } finally {
            _defaultImport = null;
          }
        } else {
          stage = 'shared-import';
          await incoming;
        }
      } else {
        await loadIfNeeded();
      }
      songbookDebug(
        'ready songs=$_songbookSongs references=$_songbookReferences',
      );
      return repository;
    } catch (error, stack) {
      songbookDebugFailure(stage, error, stack);
      if (ownsConnection) await opened?.close();
      rethrow;
    }
  }

  Future<bool> _hasCurrentImport(DatabaseExecutor database) async {
    final rows = await database.rawQuery(
      '''
      SELECT
        (SELECT catalog_version FROM songbook_import
          WHERE source_volume = ? LIMIT 1) AS version,
        (SELECT row_count FROM songbook_import
          WHERE source_volume = ? LIMIT 1) AS reference_count,
        (SELECT COUNT(*) FROM songbook_song) AS song_count,
        (SELECT COUNT(*) FROM songbook_reference) AS stored_references
    ''',
      [_songbookVolume, _songbookVolume],
    );
    final state = rows.single;
    if (kDebugMode) {
      final storedVersion = state['version'];
      final safeVersion =
          storedVersion is String &&
              RegExp(r'^[a-zA-Z0-9-]{1,60}$').hasMatch(storedVersion)
          ? storedVersion
          : 'none-or-invalid';
      songbookDebug(
        'catalog-check stored-version=$safeVersion '
        'songs=${state['song_count']} references=${state['stored_references']}',
      );
    }
    return state['version'] == _songbookVersion &&
        state['reference_count'] == _songbookReferences &&
        state['song_count'] == _songbookSongs &&
        state['stored_references'] == _songbookReferences;
  }

  Future<void> importAsset(String content) async {
    songbookDebug('import-prepare');
    final prepared = await compute(_prepareAsset, content);
    songbookDebug(
      'import-prepared songs=${prepared.songs.length} references=${prepared.references.length}',
    );
    await db.transaction((txn) async {
      if (await _hasCurrentImport(txn)) return;
      // Older installations may need missing rows as well as v6 category
      // updates. Preserve song IDs and their dependent Discover history.
      await _insertMissing(txn, 'songbook_song', prepared.songs);
      await _insertMissing(txn, 'songbook_reference', prepared.references);
      await _applyClassifications(txn, prepared.songs);
      await txn.execute('''
        CREATE INDEX IF NOT EXISTS songbook_song_order_idx
        ON songbook_song (search_title, search_artist, original_number, id)
      ''');
      await txn.insert('songbook_import', {
        'source_volume': _songbookVolume,
        'catalog_version': _songbookVersion,
        'imported_at_ms': DateTime.now().toUtc().millisecondsSinceEpoch,
        'row_count': prepared.references.length,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      if (!await _hasCurrentImport(txn)) {
        throw const FormatException('Songbook import counts do not agree');
      }
    });
  }

  static ({
    List<Map<String, Object?>> songs,
    List<Map<String, Object?>> references,
  })
  _prepareAsset(String content) {
    final source = jsonDecode(content) as Map<String, dynamic>;
    if (source['catalog_version'] != _songbookVersion ||
        source['source_volume'] != _songbookVolume ||
        source['source_pages'] != _basePages ||
        source['addition_pages_by_volume'] is! Map<String, dynamic> ||
        source['raw_count'] != _songbookReferences ||
        source['entries'] is! List ||
        source['references'] is! List) {
      throw const FormatException('Incomplete songbook asset');
    }
    final entries = source['entries'] as List<dynamic>;
    final references = source['references'] as List<dynamic>;
    if (entries.length != _songbookSongs ||
        entries.length != source['unique_count'] ||
        references.length != _songbookReferences ||
        entries.length + source['duplicates_consolidated'] !=
            _songbookReferences) {
      throw const FormatException('Songbook counts do not agree');
    }
    final songIds = <String>{};
    final sourceIds = <String>{};
    final basePages = <int>{};
    final additionPages =
        source['addition_pages_by_volume'] as Map<String, dynamic>;
    int pageLimit(int? volume) =>
        volume == null ? _basePages : additionPages['$volume'] as int? ?? 0;
    final preparedSongs = <Map<String, Object?>>[];
    final preparedRefs = <Map<String, Object?>>[];
    for (final item in entries) {
      final row = item as Map<String, dynamic>;
      final id = row['id'] as String;
      final number = row['original_number'] as String;
      final title = row['title'] as String;
      final artist = row['artist'] as String;
      final category = row['category'] as String;
      final volume = row['source_volume'] as int?;
      final page = row['source_page'] as int;
      final isKoke = _kokeNumber.hasMatch(number);
      if (!songIds.add(id) ||
          !(isKoke
              ? volume == null && page == 1
              : _platinumNumber.hasMatch(number)) ||
          title.trim().isEmpty ||
          page < 1 ||
          page > pageLimit(volume) ||
          !songbookCategories.skip(1).contains(category)) {
        throw const FormatException('Invalid songbook song');
      }
      preparedSongs.add({
        'id': id,
        'source_volume': isKoke
            ? (row['source_batch'] == _extendedBatch
                  ? 'K-OKE Karaoke Extended 02A'
                  : 'K-OKE Karaoke Priority')
            : volume == null
            ? _songbookVolume
            : 'Platinum Karaoke P-Series Volume $volume',
        'original_number': number,
        'title': title,
        'artist': artist,
        'category': category,
        'classification_reason': row['classification_reason'] as String,
        'source_page': page,
        'search_title': _normalizeOfflineSearch(title),
        'search_artist': _normalizeOfflineSearch(artist),
      });
    }
    for (final item in references) {
      final row = item as Map<String, dynamic>;
      final id = row['id'] as String;
      final songId = row['song_id'] as String;
      final number = row['original_number'] as String;
      final volume = row['source_volume'] as int?;
      final page = row['source_page'] as int;
      final column = row['source_column'] as int;
      final isKoke = _kokeNumber.hasMatch(number);
      final record = row['source_record'];
      if (!sourceIds.add(id) ||
          !songIds.contains(songId) ||
          !(isKoke
              ? volume == null &&
                    page == 1 &&
                    column == 1 &&
                    record is int &&
                    record > 0
              : _platinumNumber.hasMatch(number)) ||
          (row['title'] as String).trim().isEmpty ||
          page < 1 ||
          page > pageLimit(volume) ||
          column < 1 ||
          column > 3) {
        throw const FormatException('Invalid songbook source reference');
      }
      if (!isKoke && volume == null) basePages.add(page);
      preparedRefs.add({
        'id': id,
        'song_id': songId,
        'original_number': number,
        'title': row['title'],
        'artist': row['artist'],
        'source_page': page,
        'source_column': column,
      });
    }
    if (basePages.length != _basePages) {
      throw const FormatException('Missing Volume 59 PDF page');
    }
    return (songs: preparedSongs, references: preparedRefs);
  }

  Future<void> _applyClassifications(
    Transaction txn,
    List<Map<String, Object?>> songs,
  ) async {
    final pending = {
      for (final row in await txn.query(
        'songbook_song',
        columns: ['id'],
        where: 'category = ?',
        whereArgs: ['Needs review'],
      ))
        row['id'],
    };
    final revised = songs.where(
      (song) =>
          pending.contains(song['id']) &&
          (song['category'] == 'OPM' || song['category'] == 'International'),
    );
    final batch = txn.batch();
    for (final song in revised) {
      batch.update(
        'songbook_song',
        {
          'category': song['category'],
          'classification_reason': song['classification_reason'],
        },
        where: 'id = ?',
        whereArgs: [song['id']],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> _insertMissing(
    Transaction txn,
    String table,
    List<Map<String, Object?>> rows,
  ) async {
    final existing = {
      for (final row in await txn.query(table, columns: ['id'])) row['id'],
    };
    final pending = rows.where((row) => !existing.contains(row['id'])).toList();
    songbookDebug(
      'import-table $table existing=${existing.length} pending=${pending.length}',
    );
    for (var start = 0; start < pending.length; start += 250) {
      final batch = txn.batch();
      for (final row in pending.skip(start).take(250)) {
        batch.insert(table, row);
      }
      await batch.commit(noResult: true);
    }
  }

  @override
  Future<List<SongbookEntry>> browse({
    required String category,
    String letter = '',
    String query = '',
    int page = 0,
  }) async {
    if (!songbookCategories.contains(category)) {
      throw ArgumentError.value(category);
    }
    if (letter.isNotEmpty && !RegExp(r'^[A-Z]$').hasMatch(letter)) {
      throw ArgumentError.value(letter);
    }
    if (page < 0) throw ArgumentError.value(page);
    final normalized = _normalizeOfflineSearch(query);
    final where = StringBuffer('1=1');
    final args = <Object?>[];
    if (category == 'OPM') {
      final placeholders = List.filled(
        songbookOpmCategories.length,
        '?',
      ).join(', ');
      where.write(' AND s.category IN ($placeholders)');
      args.addAll(songbookOpmCategories);
    } else if (category != 'All') {
      where.write(' AND s.category = ?');
      args.add(category);
    }
    if (letter.isNotEmpty) {
      where.write(' AND s.search_title LIKE ?');
      args.add('${letter.toLowerCase()}%');
    }
    if (_kokeNumber.hasMatch(normalized)) {
      where.write(
        ' AND s.id IN (SELECT song_id FROM songbook_reference '
        'WHERE original_number = ? UNION '
        'SELECT id FROM songbook_song WHERE search_title = ?)',
      );
      args.addAll([normalized, normalized]);
    } else {
      for (final term
          in normalized.split(' ').where((term) => term.isNotEmpty)) {
        where.write(' AND (s.search_title LIKE ? OR s.search_artist LIKE ?');
        args.addAll(['%$term%', '%$term%']);
        if (_kokeNumber.hasMatch(term)) {
          where.write(
            ' OR s.id IN (SELECT song_id FROM songbook_reference '
            'WHERE original_number = ?)',
          );
          args.add(term);
        } else if (_numberFragment.hasMatch(term)) {
          // Existing Platinum number searches keep matching printed aliases
          // and partial numbers, without matching substrings of K-OKE codes.
          where.write(
            ' OR EXISTS (SELECT 1 FROM songbook_reference r '
            'WHERE r.song_id = s.id AND r.original_number LIKE ? '
            'AND length(r.original_number) < 6)',
          );
          args.add('%$term%');
        }
        where.write(')');
      }
    }
    final rows = await db.rawQuery(
      '''
      SELECT s.id, s.original_number, s.title, s.artist, s.category,
        s.source_page,
        (SELECT group_concat(r.original_number, ',')
          FROM songbook_reference r WHERE r.song_id = s.id) AS source_numbers
      FROM songbook_song s WHERE $where
      ORDER BY s.search_title, s.search_artist, s.original_number, s.id
      LIMIT ? OFFSET ?
    ''',
      [...args, songbookPageSize, page * songbookPageSize],
    );
    return rows.map(SongbookEntry.fromRow).toList(growable: false);
  }

  @override
  Future<void> close() => closeOnDispose ? db.close() : Future<void>.value();
}
