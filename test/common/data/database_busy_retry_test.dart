import 'dart:io';

import 'package:dualmate/common/data/database_access.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test(
    'open configures busy_timeout and preserves active transactions',
    () async {
      sqfliteFfiInit();
      final dir = await Directory.systemTemp.createTemp('dualmate_db_test_');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/Database.db';

      final db = await DatabaseAccess.open(path, factory: databaseFactoryFfi);
      addTearDown(db.close);

      final timeout = await db.rawQuery('PRAGMA busy_timeout');
      expect(timeout.single.values.single, 5000);
      expect((db as dynamic).options?.rollbackActiveTransactionOnOpen, isFalse);
    },
  );

  test(
    'transaction waits for another SQLite connection to release its lock',
    () async {
      sqfliteFfiInit();
      final dir = await Directory.systemTemp.createTemp('dualmate_db_lock_');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/Database.db';

      final db = await DatabaseAccess.open(path, factory: databaseFactoryFfi);
      addTearDown(db.close);
      final holder = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      addTearDown(holder.close);

      await holder.execute('BEGIN IMMEDIATE');
      final access = DatabaseAccess(database: db);
      final pending = access.transaction((tx) => tx.query('TimetableSources'));
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await holder.execute('COMMIT');

      expect(await pending, isEmpty);
    },
  );

  test('a busy database open can be retried', () async {
    final db = _BusyDatabase();
    final factory = _BusyFactory(db);

    expect(await DatabaseAccess.open('test.db', factory: factory), same(db));
    expect(factory.attempts, 2);
  });

  test('a busy BEGIN IMMEDIATE retries before invoking the callback', () async {
    final db = _BusyDatabase(beginFailures: 1);
    final access = DatabaseAccess(database: db);
    var calls = 0;

    expect(await access.transaction((_) async => ++calls), 1);
    expect(db.attempts, 2);
    expect(calls, 1);
  });

  test('a busy error in the transaction body does not replay it', () async {
    final db = _BusyDatabase();
    final access = DatabaseAccess(database: db);
    final error = _SqlError(5);
    var calls = 0;

    await expectLater(
      access.transaction<void>((_) async {
        calls++;
        throw error;
      }),
      throwsA(same(error)),
    );
    expect(db.attempts, 1);
    expect(calls, 1);
  });

  test('an unrelated database error does not retry', () async {
    final db = _BusyDatabase(beginFailures: 1, code: 14);
    final access = DatabaseAccess(database: db);

    await expectLater(
      access.transaction((_) async {}),
      throwsA(isA<_SqlError>()),
    );
    expect(db.attempts, 1);
  });

  test('a persistently busy database stops retrying', () async {
    final db = _BusyDatabase(beginFailures: 10, code: 773);
    final access = DatabaseAccess(database: db);

    await expectLater(
      access.transaction((_) async => fail('The transaction never began')),
      throwsA(isA<_SqlError>()),
    );
    expect(db.attempts, 5);
  });
}

class _BusyFactory implements DatabaseFactory {
  final Database database;
  var attempts = 0;

  _BusyFactory(this.database);

  @override
  Future<Database> openDatabase(
    String path, {
    OpenDatabaseOptions? options,
  }) async {
    if (++attempts == 1) throw _SqlError(5);
    return database;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _BusyDatabase implements Database {
  final int beginFailures;
  final int code;
  var attempts = 0;

  _BusyDatabase({this.beginFailures = 0, this.code = 5});

  @override
  Future<T> transaction<T>(
    Future<T> Function(Transaction txn) action, {
    bool? exclusive,
  }) async {
    if (++attempts <= beginFailures) throw _SqlError(code);
    return action(_Transaction());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Transaction implements Transaction {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SqlError extends DatabaseException {
  final int code;

  _SqlError(this.code) : super('SQLite error $code');

  @override
  int getResultCode() => code;

  @override
  Object? get result => null;
}
