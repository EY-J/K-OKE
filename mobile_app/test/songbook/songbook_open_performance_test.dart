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
    Future<String> loadAsset() async {
      assetLoads++;
      return File('assets/songbook/platinum-p59-v2.json').readAsString();
    }

    final coldWatch = Stopwatch()..start();
    final cold = await SongbookRepository.open(
      factory: databaseFactoryFfi,
      path: path,
      loadAsset: loadAsset,
    );
    coldWatch.stop();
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
    await warm.close();
    // A verified import must skip loading and parsing the full asset.
    expect(assetLoads, 0);
    // These host-side figures diagnose work, not Android profile-mode FPS.
    // ignore: avoid_print
    print(
      'SONGBOOK_OPEN_OPTIMIZED cold_ms=${coldWatch.elapsedMilliseconds} warm_ms=${warmWatch.elapsedMilliseconds} warm_asset_loads=$assetLoads',
    );
  }, timeout: const Timeout(Duration(minutes: 2)));
}
