import 'package:dualmate/common/data/database_access.dart';
import 'package:dualmate/schedule/data/schedule_entry_entity.dart';
import 'package:dualmate/schedule/model/schedule.dart';

class ScheduleEntryRepository {
  final DatabaseAccess _database;

  ScheduleEntryRepository(this._database);

  Future<Schedule> queryScheduleBetweenDates(
    DateTime start,
    DateTime end,
  ) async {
    var rows = await _database.queryRows(
      ScheduleEntryEntity.tableName(),
      where: ScheduleEntryEntity.overlappingWindow,
      whereArgs: [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch],
    );

    return Schedule.fromList(rows.map(ScheduleEntryEntity.decode).toList());
  }
}
