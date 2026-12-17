import 'dart:io';

import 'package:sqflite/sqflite.dart';

import 'migration_001.dart';
import 'migration_002.dart';
import 'migration_003.dart';
import 'migration_004.dart';
import 'migration_005.dart';
import 'migration_006.dart';
import 'migration_007.dart';
import 'migration_008.dart';
import 'migration_009.dart';
import 'migration_010.dart';
import 'migration_011.dart';
import 'migration_012.dart';
import 'migration_013.dart';
import 'migration_014.dart';
import 'migration_015.dart';
import 'migration_016.dart';

const catalogDatabaseName = 'koke_catalog.db';

/// Opens the phone's metadata database with explicit, ordered migrations.
Future<Database> openCatalogDatabase({
  DatabaseFactory? factory,
  String? path,
  bool singleInstance = true,
}) async {
  final selectedFactory = factory ?? databaseFactory;
  final selectedPath =
      path ??
      '${await selectedFactory.getDatabasesPath()}'
          '${Platform.pathSeparator}$catalogDatabaseName';
  return selectedFactory.openDatabase(
    selectedPath,
    options: OpenDatabaseOptions(
      singleInstance: singleInstance,
      version: catalogSchemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
        await db.execute('PRAGMA secure_delete = ON');
      },
      onCreate: (db, version) async {
        await migrateCatalogToV1(db);
        if (version >= 2) await migrateCatalogToV2(db);
        if (version >= 3) await migrateCatalogToV3(db);
        if (version >= 4) await migrateCatalogToV4(db);
        if (version >= 5) await migrateCatalogToV5(db);
        if (version >= 6) await migrateCatalogToV6(db);
        if (version >= 7) await migrateCatalogToV7(db);
        if (version >= 8) await migrateCatalogToV8(db);
        if (version >= 9) await migrateCatalogToV9(db);
        if (version >= 10) await migrateCatalogToV10(db);
        if (version >= 11) await migrateCatalogToV11(db);
        if (version >= 12) await migrateCatalogToV12(db);
        if (version >= 13) await migrateCatalogToV13(db);
        if (version >= 14) await migrateCatalogToV14(db);
        if (version >= 15) await migrateCatalogToV15(db);
        if (version >= 16) await migrateCatalogToV16(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 1 && newVersion >= 1) {
          await migrateCatalogToV1(db);
        }
        if (oldVersion < 2 && newVersion >= 2) {
          await migrateCatalogToV2(db);
        }
        if (oldVersion < 3 && newVersion >= 3) {
          await migrateCatalogToV3(db);
        }
        if (oldVersion < 4 && newVersion >= 4) {
          await migrateCatalogToV4(db);
        }
        if (oldVersion < 5 && newVersion >= 5) {
          await migrateCatalogToV5(db);
        }
        if (oldVersion < 6 && newVersion >= 6) {
          await migrateCatalogToV6(db);
        }
        if (oldVersion < 7 && newVersion >= 7) {
          await migrateCatalogToV7(db);
        }
        if (oldVersion < 8 && newVersion >= 8) {
          await migrateCatalogToV8(db);
        }
        if (oldVersion < 9 && newVersion >= 9) {
          await migrateCatalogToV9(db);
        }
        if (oldVersion < 10 && newVersion >= 10) {
          await migrateCatalogToV10(db);
        }
        if (oldVersion < 11 && newVersion >= 11) {
          await migrateCatalogToV11(db);
        }
        if (oldVersion < 12 && newVersion >= 12) {
          await migrateCatalogToV12(db);
        }
        if (oldVersion < 13 && newVersion >= 13) {
          await migrateCatalogToV13(db);
        }
        if (oldVersion < 14 && newVersion >= 14) {
          await migrateCatalogToV14(db);
        }
        if (oldVersion < 15 && newVersion >= 15) {
          await migrateCatalogToV15(db);
        }
        if (oldVersion < 16 && newVersion >= 16) {
          await migrateCatalogToV16(db);
        }
      },
    ),
  );
}
