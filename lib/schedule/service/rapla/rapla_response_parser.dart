import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/rapla/rapla_several_months_response_parser.dart';
import 'package:dualmate/schedule/service/rapla/rapla_week_response_parser.dart';
import 'package:html/parser.dart' show parse;

class RaplaResponseParser {
  ScheduleQueryResult parseSchedule(
    String responseBody, {
    DateTime? requestedMonday,
  }) {
    var document = parse(responseBody);

    var weekTable = document.getElementsByClassName("week_table");
    var monthTable = document.getElementsByClassName("month_table");

    if (weekTable.isNotEmpty) {
      return RaplaWeekResponseParser.parseWeeklyTable(
        document,
        weekTable[0],
        requestedMonday: requestedMonday,
      );
    } else if (monthTable.isNotEmpty) {
      return RaplaSeveralMonthsResponseParser.parseSeveralMonthlyTables(
        document,
        monthTable,
      );
    }

    return ScheduleQueryResult(Schedule(), [
      ParseError.missingRange(
        "Did not find a week_table and month_table class",
        StackTrace.current,
      ),
    ]);
  }
}
