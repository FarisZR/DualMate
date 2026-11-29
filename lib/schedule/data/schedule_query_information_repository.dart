import 'package:dualmate/common/data/database_access.dart';
import 'package:dualmate/schedule/data/schedule_query_information_entity.dart';
import 'package:dualmate/schedule/model/schedule_query_information.dart';

class ScheduleQueryInformationRepository {
  final DatabaseAccess _database;

  ScheduleQueryInformationRepository(this._database);

  Future<List<ScheduleQueryInformation>> getQueryInformationBetweenDates(
    DateTime start,
    DateTime end,
  ) async {
    var rows = await _database.queryRows(
      ScheduleQueryInformationEntity.tableName(),
      where: ScheduleQueryInformationEntity.coversWindow,
      whereArgs: [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch],
    );

    return rows.map(ScheduleQueryInformationEntity.decode).toList();
  }
}
