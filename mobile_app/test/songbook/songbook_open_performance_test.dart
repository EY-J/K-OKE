import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/songbook/songbook_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('warm Songbook open reuses the verified import', () async {
    final temporary = await Directory.systemTemp.createTemp('koke-songbook-');
    addTearDown(() => temporary.delete(recursive: true));
    final path = '${temporary.path}/catalog.db';
    var assetLoads = 0;
    var assetReadMs = 0;
    final beforeColdRss = ProcessInfo.currentRss;
    Future<String> loadAsset() async {
      assetLoads++;
      final watch = Stopwatch()..start();
      final asset = await File(songbookAssetPath).readAsString();
      assetReadMs = watch.elapsedMilliseconds;
      return asset;
    }

    final coldWatch = Stopwatch()..start();
    final cold = await SongbookRepository.open(
      factory: databaseFactoryFfi,
      path: path,
      loadAsset: loadAsset,
    );
    coldWatch.stop();
    final coldRss = ProcessInfo.currentRss;
    final databaseBytes = await File(path).length();
    final songCount =
        (await cold.db.rawQuery('SELECT COUNT(*) AS n FROM songbook_song'))
                .single['n']
            as int;
    await cold.close();
    expect(assetLoads, 1);

    assetLoads = 0;
    final warmWatch = Stopwatch()..start();
    final warm = await SongbookRepository.open(
      factory: databaseFactoryFfi,
      path: path,
      loadAsset: loadAsset,
    );
    warmWatch.stop();
    final scenarios = {
      'first_page': (category: 'All', letter: '', query: '', page: 0),
      'last_page': (
        category: 'All',
        letter: '',
        query: '',
        page: (songCount - 1) ~/ songbookPageSize,
      ),
      'title': (
        category: 'All',
        letter: '',
        query: 'Raining in Manila',
        page: 0,
      ),
      'artist': (category: 'OPM', letter: 'P', query: 'BINI', page: 0),
      'number': (category: 'All', letter: '', query: '111250', page: 0),
    };
    for (final scenario in scenarios.entries) {
      final input = scenario.value;
      final times = <int>[];
      for (var run = 0; run < 20; run++) {
        final watch = Stopwatch()..start();
        final results = await warm.browse(
          category: input.category,
          letter: input.letter,
          query: input.query,
          page: input.page,
        );
        watch.stop();
        times.add(watch.elapsedMicroseconds);
        expect(results, isNotEmpty);
      }
      times.sort();
      // Host SQLite timings characterize the fixture, not device performance.
      // ignore: avoid_print
      print(
        'SONGBOOK_BROWSE ${scenario.key} median_us=${times[10]} p95_us=${times[18]}',
      );
    }
    final numberPlan = await warm.db.rawQuery(
      'EXPLAIN QUERY PLAN SELECT song_id FROM songbook_reference WHERE original_number = ?',
      ['100017'],
    );
    expect(
      numberPlan.map((row) => row['detail']).join(),
      contains('songbook_reference_number_idx'),
    );
    final pagePlan = await warm.db.rawQuery(
      'EXPLAIN QUERY PLAN SELECT id FROM songbook_song ORDER BY search_title, search_artist, original_number, id LIMIT 50',
    );
    expect(
      pagePlan.map((row) => row['detail']).join(),
      contains('songbook_song_order_idx'),
    );
    await warm.close();
    // A verified import must skip loading and parsing the full asset.
    expect(assetLoads, 0);
    // These host-side figures diagnose work, not Android profile-mode FPS.
    // ignore: avoid_print
    print(
      'SONGBOOK_OPEN_OPTIMIZED cold_ms=${coldWatch.elapsedMilliseconds} warm_ms=${warmWatch.elapsedMilliseconds} warm_asset_loads=$assetLoads asset_read_ms=$assetReadMs database_bytes=$databaseBytes rss_before=$beforeColdRss rss_after_cold=$coldRss peak_rss=${ProcessInfo.maxRss}',
    );
  }, timeout: const Timeout(Duration(minutes: 2)));
}
