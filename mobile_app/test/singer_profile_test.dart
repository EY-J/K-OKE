import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:koke_mobile/singer_profile.dart';

void main() {
  sqfliteFfiInit();

  test('nickname suggestion survives storage recreation', () async {
    final folder = await Directory.systemTemp.createTemp('koke-nickname-test-');
    final path = '${folder.path}/nickname.db';
    try {
      expect(
        await SingerNicknameStore.read(factory: databaseFactoryFfi, path: path),
        isEmpty,
      );
      await SingerNicknameStore.write(
        'Alex',
        factory: databaseFactoryFfi,
        path: path,
      );
      expect(
        await SingerNicknameStore.read(factory: databaseFactoryFfi, path: path),
        'Alex',
      );
      await SingerNicknameStore.write(
        'Jamie',
        factory: databaseFactoryFfi,
        path: path,
      );
      expect(
        await SingerNicknameStore.read(factory: databaseFactoryFfi, path: path),
        'Jamie',
      );
    } finally {
      await folder.delete(recursive: true);
    }
  });
}
