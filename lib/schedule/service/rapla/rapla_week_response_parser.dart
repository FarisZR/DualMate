import 'package:dualmate/dualis/service/parsing/parsing_utils.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/rapla/rapla_parsing_utils.dart';
import 'package:html/dom.dart';
import 'package:intl/intl.dart';

///
/// Implements the parsing of the rapla service when the response is a week
/// table
///
class RaplaWeekResponseParser {
  static ScheduleQueryResult parseWeeklyTable(
    Document document,
    Element weekTable, {
    DateTime? requestedMonday,
  }) {
    var dates = _readDatesFromHeadersOrThrow(
      document,
      weekTable,
      requestedMonday,
    );
    var allRows = weekTable.getElementsByTagName("tr");

    var allEntries = <ScheduleEntry>[];
    var parseErrors = <ParseError>[];

    for (var row in allRows) {
      var currentDayInWeekIndex = 0;
      for (var cell in row.children) {
        if (cell.localName != "td") continue;

        // Skip all spacer cells. They are only used for the alignment in the html page
        if (cell.classes.contains("week_number")) continue;
        if (cell.classes.contains("week_header")) continue;
        if (cell.classes.contains("week_smallseparatorcell")) continue;
        if (cell.classes.contains("week_smallseparatornolinecell")) continue;
        if (cell.classes.contains("week_smallseparatorcell_black")) continue;
        if (cell.classes.contains("week_emptycell_black")) continue;
        if (cell.classes.contains("week_emptynolinecell")) continue;

        // The week_separatorcell and week_separatorcell_black cell types mark
        // the end of a column
        if (cell.classes.contains("week_separatorcell_black") ||
            cell.classes.contains("week_separatorcell") ||
            cell.classes.contains("week_separatornolinecell")) {
          currentDayInWeekIndex = currentDayInWeekIndex + 1;
          continue;
        }

        assert(currentDayInWeekIndex < dates.length + 1);

        // The important information is inside a week_block cell
        if (cell.classes.contains("week_block")) {
          try {
            var entry = RaplaParsingUtils.extractScheduleEntryOrThrow(
              cell,
              dates[currentDayInWeekIndex],
            );

            allEntries.add(entry);
          } catch (exception, trace) {
            parseErrors.add(ParseError(exception, trace));
          }
        }
      }
    }

    allEntries.sort(
      (ScheduleEntry e1, ScheduleEntry e2) => e1.start.compareTo(e2.start),
    );

    return ScheduleQueryResult(Schedule.fromList(allEntries), parseErrors);
  }

  static List<DateTime> _readDatesFromHeadersOrThrow(
    Document document,
    Element weekTable,
    DateTime? requestedMonday,
  ) {
    final headers = weekTable.getElementsByClassName('week_header');
    if (headers.isEmpty) throw ElementNotFoundParseException('week headers');

    final datesWithoutYear = headers.map(_dateLabel).toList();
    final year = document
        .querySelector('select[name="year"] option[selected]')
        ?.text
        .trim();
    if (year != null && year.isNotEmpty) {
      final format = DateFormat('dd.MM.yyyy');
      return datesWithoutYear
          .map((date) => format.parseStrict('$date$year'))
          .toList();
    }
    return _datesFromRequestedWeek(requestedMonday, datesWithoutYear);
  }

  static String _dateLabel(Element header) {
    final label = header.text.trim().replaceAll(RegExp(r'\s+'), '');
    final date = RegExp(r'\d{1,2}\.\d{1,2}\.$').firstMatch(label);
    if (date == null) throw ElementNotFoundParseException('week header date');
    return date[0]!;
  }

  static List<DateTime> _datesFromRequestedWeek(
    DateTime? monday,
    List<String> labels,
  ) {
    // A compact weekly view can omit both weekend columns and the date picker.
    // Only infer a year when the returned dates match the requested week.
    if (monday == null || (labels.length != 5 && labels.length != 7)) {
      throw ElementNotFoundParseException("year selector");
    }
    return List.generate(labels.length, (index) {
      final date = addDays(monday, index);
      final parts = labels[index].split('.');
      if (int.parse(parts[0]) != date.day ||
          int.parse(parts[1]) != date.month) {
        throw ElementNotFoundParseException('year selector for requested week');
      }
      return date;
    });
  }
}
