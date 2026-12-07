import 'package:dualmate/common/data/database_path_provider.dart';
import 'package:dualmate/common/data/sql_scripts.dart';
import 'package:sqflite/sqflite.dart';

class DatabaseAccess {
  final Database? _providedDatabase;
  DatabaseAccess({Database? database}) : _providedDatabase = database;
  static const String _databaseName = "Database.db";
  static Future<Database>? _openingDatabase;
  static const _busyRetryDelays = [
    Duration(milliseconds: 50),
    Duration(milliseconds: 100),
    Duration(milliseconds: 200),
    Duration(milliseconds: 400),
  ];

  Future<Database> get _database async {
    if (_providedDatabase != null) return _providedDatabase;
    final opening = _openingDatabase ??= getDatabasePath(_databaseName)
        .then(open);
    try {
      return await opening;
    } catch (_) {
      if (identical(_openingDatabase, opening)) _openingDatabase = null;
      rethrow;
    }
  }

  static Future<Database> open(String path, {DatabaseFactory? factory}) {
    return _retryBusy(
      () => (factory ?? databaseFactory).openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: SqlScripts.databaseMigrationScripts.length,
          rollbackActiveTransactionOnOpen: false,
          onConfigure: (db) => db.rawQuery('PRAGMA busy_timeout = 5000'),
          onCreate: (db, version) => _migrate(db, 0, version),
          onUpgrade: _migrate,
        ),
      ),
    );
  }

  static Future<T> _retryBusy<T>(
    Future<T> Function() operation, {
    bool Function()? canRetry,
  }) async {
    for (final delay in _busyRetryDelays) {
      try {
        return await operation();
      } on DatabaseException catch (error) {
        // The low byte is SQLite's primary result code, also for BUSY variants.
        final code = error.getResultCode();
        if (code == null || (code & 0xff) != 5 || canRetry?.call() == false) {
          rethrow;
        }
        await Future<void>.delayed(delay);
      }
    }
    return operation();
  }

  static Future<void> _migrate(Database db, int from, int to) async {
    for (var version = from; version < to; version++) {
      for (final statement in SqlScripts.databaseMigrationScripts[version]) {
        try {
          await db.execute(statement);
        } on DatabaseException catch (error) {
          // A rollback to v2 lowers the version but keeps added columns.
          if (!error.toString().contains('duplicate column name')) rethrow;
        }
      }
    }
  }

  Future<int> insertOrReplace(String table, Map<String, dynamic> row) async {
    Database db = await _database;
    return await db.insert(
      table,
      row,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Map<String, dynamic>>> rawQuery(
    String sql,
    List<dynamic> parameters,
  ) async {
    Database db = await _database;
    return await db.rawQuery(sql, parameters);
  }

  Future<List<Map<String, dynamic>>> queryRows(
    String table, {
    String? where,
    List<dynamic>? whereArgs,
    String? orderBy,
  }) async {
    final db = await _database;
    return db.query(
      table,
      where: where,
      whereArgs: whereArgs,
      orderBy: orderBy,
    );
  }

  Future<int> deleteWhere(
    String table, {
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    Database db = await _database;
    return await db.delete(table, where: where, whereArgs: whereArgs);
  }

  Future<T> transaction<T>(
    Future<T> Function(DatabaseExecutor executor) action,
  ) async {
    final db = await _database;
    var started = false;
    return _retryBusy(
      () => db.transaction((tx) {
        started = true;
        return action(tx);
      }),
      // Replaying the callback or retrying a failed commit could repeat writes.
      canRetry: () => !started,
    );
  }
}
