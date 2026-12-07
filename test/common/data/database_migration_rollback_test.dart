import 'dart:io';

import 'package:dualmate/common/data/database_access.dart';
import 'package:dualmate/common/data/sql_scripts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test(
    'upgrading again after a rollback to v2 keeps the database usable',
    () async {
      sqfliteFfiInit();
      final dir = await Directory.systemTemp.createTemp('rollback-');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/Database.db';
      final factory = databaseFactoryFfi;

      final upgraded = await DatabaseAccess.open(path, factory: factory);
      await upgraded.insert('CanteenCacheState', {
        'id': 1,
        'locationId': 'old',
      });
      await upgraded.close();

      // v2 only knows seven versions and keeps the newer tables and columns.
      final v2 = await factory.openDatabase(
        path,
        options: OpenDatabaseOptions(version: 7),
      );
      await v2.insert('DateEntries', {'date': 1, 'description': 'cached'});
      await v2.close();

      final reupgraded = await DatabaseAccess.open(path, factory: factory);
      addTearDown(reupgraded.close);
      expect(
        await reupgraded.getVersion(),
        SqlScripts.databaseMigrationScripts.length,
      );
      expect(
        (await reupgraded.query('DateEntries')).single['description'],
        'cached',
      );
      // v2 may have switched canteens without updating this state.
      expect(await reupgraded.query('CanteenCacheState'), isEmpty);
    },
  );
}
