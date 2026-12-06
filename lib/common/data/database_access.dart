import 'package:dualmate/common/data/database_path_provider.dart';
import 'package:dualmate/common/data/sql_scripts.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

class DatabaseAccess {
  final Database? _providedDatabase;
  DatabaseAccess({Database? database}) : _providedDatabase = database;
  static const String _databaseName = "Database.db";
  static const int _busyTimeoutMs = 5000;
  static const List<Duration> _busyRetryDelays = [
    Duration(milliseconds: 100),
    Duration(milliseconds: 250),
    Duration(milliseconds: 500),
  ];
  static Future<Database>? _openingDatabase;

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
    return _retryIfBusy(
      () => (factory ?? databaseFactory).openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: SqlScripts.databaseMigrationScripts.length,
          onConfigure: (db) async {
            await db.rawQuery('PRAGMA busy_timeout = $_busyTimeoutMs');
          },
          onCreate: (db, version) => _migrate(db, 0, version),
          onUpgrade: _migrate,
        ),
      ),
    );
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

  Future<int> insertOrReplace(String table, Map<String, dynamic> row) =>
      _retryIfBusy(() async {
        final db = await _database;
        return db.insert(
          table,
          row,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      });

  Future<List<Map<String, dynamic>>> rawQuery(
    String sql,
    List<dynamic> parameters,
  ) => _retryIfBusy(() async {
    final db = await _database;
    return db.rawQuery(sql, parameters);
  });

  Future<List<Map<String, dynamic>>> queryRows(
    String table, {
    String? where,
    List<dynamic>? whereArgs,
    String? orderBy,
  }) => _retryIfBusy(() async {
    final db = await _database;
    return db.query(
      table,
      where: where,
      whereArgs: whereArgs,
      orderBy: orderBy,
    );
  });

  Future<int> deleteWhere(
    String table, {
    String? where,
    List<dynamic>? whereArgs,
  }) => _retryIfBusy(() async {
    final db = await _database;
    return db.delete(table, where: where, whereArgs: whereArgs);
  });

  Future<T> transaction<T>(
    Future<T> Function(DatabaseExecutor executor) action,
  ) => _retryIfBusy(() async {
    final db = await _database;
    return db.transaction(action);
  });

  @visibleForTesting
  static Future<T> retryIfBusyForTest<T>(Future<T> Function() action) =>
      _retryIfBusy(action);

  static Future<T> _retryIfBusy<T>(Future<T> Function() action) async {
    for (var attempt = 0; ; attempt++) {
      try {
        return await action();
      } on DatabaseException catch (error) {
        if (!_isDatabaseLocked(error) || attempt >= _busyRetryDelays.length) {
          rethrow;
        }
        await Future<void>.delayed(_busyRetryDelays[attempt]);
      }
    }
  }

  static bool _isDatabaseLocked(DatabaseException error) {
    final message = error.toString().toLowerCase();
    return message.contains('database is locked') ||
        message.contains('sqlite_busy');
  }
}
