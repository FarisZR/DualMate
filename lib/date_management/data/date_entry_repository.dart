import 'package:dualmate/common/data/database_access.dart';
import 'package:dualmate/date_management/data/date_entry_entity.dart';
import 'package:dualmate/date_management/model/date_entry.dart';

class DateEntryRepository {
  final DatabaseAccess _database;

  DateEntryRepository(this._database);

  Future<List<DateEntry>> queryAllDateEntries(
    String databaseName,
    String year,
  ) async {
    var rows = await _database.queryRows(
      DateEntryEntity.tableName(),
      where: "databaseName=? AND year=?",
      whereArgs: [databaseName, year],
    );

    return _rowsToDateEntries(rows);
  }

  Future<void> replaceDateEntries(
    String databaseName,
    String year,
    List<DateEntry> entries,
  ) {
    final table = DateEntryEntity.tableName();
    final rows = entries.map(
      (entry) => DateEntryEntity.fromModel(entry).toMap(),
    );
    return _database.transaction((tx) async {
      final batch = tx.batch();
      batch.delete(
        table,
        where: 'databaseName=? AND year=?',
        whereArgs: [databaseName, year],
      );
      for (final row in rows) {
        batch.insert(table, row);
      }
      await batch.commit(noResult: true);
    });
  }

  List<DateEntry> _rowsToDateEntries(List<Map<String, dynamic>> rows) {
    var dateEntries = <DateEntry>[];

    for (var row in rows) {
      dateEntries.add(DateEntryEntity.fromMap(row).asDateEntry());
    }

    return dateEntries;
  }
}
