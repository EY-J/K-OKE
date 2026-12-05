import 'package:sqflite/sqflite.dart';

/// Local suggestion only. The TV owns the active session nickname and its uniqueness.
class SingerNicknameStore {
  static Future<Database> _open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final selected = factory ?? databaseFactory;
    return selected.openDatabase(
      path ?? '${await selected.getDatabasesPath()}/koke_singer_nickname.db',
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) => db.execute(
          'CREATE TABLE preference (name TEXT PRIMARY KEY, value TEXT NOT NULL)',
        ),
      ),
    );
  }

  static Future<String> read({DatabaseFactory? factory, String? path}) async {
    final db = await _open(factory: factory, path: path);
    try {
      final rows = await db.query(
        'preference',
        where: 'name = ?',
        whereArgs: ['nickname'],
        limit: 1,
      );
      return rows.isEmpty ? '' : rows.first['value'] as String;
    } finally {
      await db.close();
    }
  }

  static Future<void> write(
    String nickname, {
    DatabaseFactory? factory,
    String? path,
  }) async {
    final db = await _open(factory: factory, path: path);
    try {
      await db.insert('preference', {
        'name': 'nickname',
        'value': nickname,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    } finally {
      await db.close();
    }
  }
}
