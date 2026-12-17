import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import '../catalog/catalog_database.dart';

const songbookAssetPath = 'assets/songbook/platinum-p59-v2.json';
const songbookPageSize = 50;
const _songbookVersion = 'platinum-p59-v2';
const _songbookVolume = 'Platinum Karaoke P-Series Volume 59';
const _songbookReferences = 7646;
const _songbookSongs = 7637;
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

  static Future<SongbookRepository> open({
    DatabaseFactory? factory,
    String? path,
    Future<String> Function()? loadAsset,
    bool? closeOnDispose,
  }) async {
    // Production Songbook and Favorites share sqflite's one catalog handle.
    // A Songbook screen borrows it; closing that screen must not close Favorites.
    final ownsConnection = closeOnDispose ?? (factory != null || path != null);
    final db = await openCatalogDatabase(
      factory: factory,
      path: path,
    );
    final repository = SongbookRepository(db, closeOnDispose: ownsConnection);
    try {
      if (!await repository._hasCurrentImport()) {
        await repository.importAsset(
          await (loadAsset ?? () => rootBundle.loadString(songbookAssetPath))(),
        );
      }
      return repository;
    } catch (_) {
      if (ownsConnection) await db.close();
      rethrow;
    }
  }

  Future<bool> _hasCurrentImport() async {
    final rows = await db.rawQuery(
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
    return state['version'] == _songbookVersion &&
        state['reference_count'] == _songbookReferences &&
        state['song_count'] == _songbookSongs &&
        state['stored_references'] == _songbookReferences;
  }

  Future<void> importAsset(String content) async {
    final source = jsonDecode(content) as Map<String, dynamic>;
    if (source['catalog_version'] != _songbookVersion ||
        source['source_volume'] != _songbookVolume ||
        source['source_pages'] != 78 ||
        source['raw_count'] != _songbookReferences ||
        source['entries'] is! List ||
        source['references'] is! List) {
      throw const FormatException('Incomplete songbook asset');
    }
    final entries = source['entries'] as List<dynamic>;
    final references = source['references'] as List<dynamic>;
    if (entries.length != source['unique_count'] ||
        references.length != _songbookReferences ||
        entries.length + source['duplicates_consolidated'] !=
            _songbookReferences) {
      throw const FormatException('Songbook counts do not agree');
    }
    final songIds = <String>{};
    final sourceIds = <String>{};
    final pages = <int>{};
    final preparedSongs = <Map<String, Object?>>[];
    final preparedRefs = <Map<String, Object?>>[];
    for (final item in entries) {
      final row = item as Map<String, dynamic>;
      final id = row['id'] as String;
      final number = row['original_number'] as String;
      final title = row['title'] as String;
      final artist = row['artist'] as String;
      final category = row['category'] as String;
      final page = row['source_page'] as int;
      if (!songIds.add(id) ||
          !RegExp(r'^\d{4,5}$').hasMatch(number) ||
          title.trim().isEmpty ||
          page < 1 ||
          page > 78 ||
          !songbookCategories.skip(1).contains(category)) {
        throw const FormatException('Invalid songbook song');
      }
      preparedSongs.add({
        'id': id,
        'source_volume': source['source_volume'],
        'original_number': number,
        'title': title,
        'artist': artist,
        'category': category,
        'classification_reason': row['classification_reason'] as String,
        'source_page': page,
        'search_title': normalizeSongbookText(title),
        'search_artist': normalizeSongbookText(artist),
      });
    }
    for (final item in references) {
      final row = item as Map<String, dynamic>;
      final id = row['id'] as String;
      final songId = row['song_id'] as String;
      final number = row['original_number'] as String;
      final page = row['source_page'] as int;
      final column = row['source_column'] as int;
      if (!sourceIds.add(id) ||
          !songIds.contains(songId) ||
          !RegExp(r'^\d{4,5}$').hasMatch(number) ||
          (row['title'] as String).trim().isEmpty ||
          page < 1 ||
          page > 78 ||
          column < 1 ||
          column > 3) {
        throw const FormatException('Invalid songbook source reference');
      }
      pages.add(page);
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
    if (pages.length != 78) throw const FormatException('Missing PDF page');
    await db.transaction((txn) async {
      final previous = await txn.query(
        'songbook_import',
        columns: ['catalog_version'],
        where: 'source_volume = ?',
        whereArgs: [source['source_volume']],
      );
      if (previous.isNotEmpty &&
          previous.single['catalog_version'] == source['catalog_version']) {
        return;
      }
      await txn.delete('songbook_reference');
      await txn.delete('songbook_song');
      for (var start = 0; start < preparedSongs.length; start += 250) {
        final batch = txn.batch();
        for (final row in preparedSongs.skip(start).take(250)) {
          batch.insert('songbook_song', row);
        }
        await batch.commit(noResult: true);
      }
      for (var start = 0; start < preparedRefs.length; start += 250) {
        final batch = txn.batch();
        for (final row in preparedRefs.skip(start).take(250)) {
          batch.insert('songbook_reference', row);
        }
        await batch.commit(noResult: true);
      }
      await txn.insert('songbook_import', {
        'source_volume': source['source_volume'],
        'catalog_version': source['catalog_version'],
        'imported_at_ms': DateTime.now().toUtc().millisecondsSinceEpoch,
        'row_count': preparedRefs.length,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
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
    final terms = normalizeSongbookText(query)
        .split(' ')
        .where((term) => term.isNotEmpty);
    final where = StringBuffer('1=1');
    final args = <Object?>[];
    if (category != 'All') {
      where.write(' AND s.category = ?');
      args.add(category);
    }
    if (letter.isNotEmpty) {
      where.write(' AND s.search_title LIKE ?');
      args.add('${letter.toLowerCase()}%');
    }
    for (final term in terms) {
      where.write(
        ' AND (s.search_title LIKE ? OR s.search_artist LIKE ? '
        'OR EXISTS (SELECT 1 FROM songbook_reference r '
        'WHERE r.song_id = s.id AND r.original_number LIKE ?))',
      );
      args.addAll(['%$term%', '%$term%', '%$term%']);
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
