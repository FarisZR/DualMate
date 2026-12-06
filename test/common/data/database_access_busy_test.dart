import 'dart:async';
import 'dart:io';

import 'package:dualmate/common/data/database_access.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('DatabaseAccess.open configures busy_timeout and waits through concurrent lock', () async {
    final dir = await Directory.systemTemp.createTemp('dualmate-busy-');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/Database.db';

    final db2 = await DatabaseAccess.open(path, factory: databaseFactoryFfi);
    addTearDown(db2.close);
    final db1 = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    addTearDown(db1.close);

    final pragma = await db2.rawQuery('PRAGMA busy_timeout');
    expect(pragma.single.values.single, greaterThanOrEqualTo(5000));

    final lockHeld = Completer<void>();
    final releaseLock = Completer<void>();
    final writer = db1.transaction((tx) async {
      await tx.insert('TimetableConfigurationState', {
        'id': 1,
        'revision': 1,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      lockHeld.complete();
      await releaseLock.future;
    });

    await lockHeld.future;
    final reader = DatabaseAccess(database: db2)
        .transaction((tx) => tx.query('TimetableConfigurationState'));
    await Future<void>.delayed(const Duration(milliseconds: 120));
    releaseLock.complete();

    await writer;
    final rows = await reader;
    expect(rows.single['revision'], 1);
  });

  test(
    'DatabaseAccess retries transient SQLITE_BUSY and rethrows other errors',
    () async {
      var attempts = 0;
      final result = await DatabaseAccess.retryIfBusyForTest(() async {
        attempts++;
        if (attempts < 3) {
          throw _FakeDatabaseException(
            'DatabaseException(database is locked (code 5 SQLITE_BUSY))',
          );
        }
        return 'ok';
      });
      expect(result, 'ok');
      expect(attempts, 3);

      var nonBusyAttempts = 0;
      await expectLater(
        DatabaseAccess.retryIfBusyForTest(() async {
          nonBusyAttempts++;
          throw _FakeDatabaseException('UNIQUE constraint failed');
        }),
        throwsA(isA<DatabaseException>()),
      );
      expect(nonBusyAttempts, 1);
    },
  );
}

class _FakeDatabaseException implements DatabaseException {
  final String message;
  _FakeDatabaseException(this.message);

  @override
  String toString() => message;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
