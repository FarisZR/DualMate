import 'package:dualmate/dualis/model/exam.dart';
import 'package:dualmate/dualis/model/exam_grade.dart';
import 'package:dualmate/common/util/parsing_utils.dart';
import 'package:html/parser.dart';

class ExamsFromModuleDetailsExtract {
  List<Exam> extractExamsFromModuleDetails(String body) {
    return parseOrThrow(() => _extractExamsFromModuleDetails(body));
  }

  List<Exam> _extractExamsFromModuleDetails(String body) {
    var document = parse(body);

    // Dualis sometimes omits <tbody>; fall back to the first table if needed
    var tbodyElements = document.getElementsByTagName("tbody");
    var tableExamsRows = tbodyElements.isNotEmpty
        ? tbodyElements.first.getElementsByTagName("tr")
        : (() {
            var tableElements = document.getElementsByTagName("table");
            if (tableElements.isEmpty) {
              throw ElementNotFoundParseException("tbody");
            }
            // Use rows directly under the table when tbody is missing
            var rows = tableElements.first.getElementsByTagName("tr");
            if (rows.isEmpty) throw ElementNotFoundParseException("tr");
            return rows;
          })();

    var exams = <Exam>[];

    for (var row in tableExamsRows) {
      // Attempt and module header rows precede their exams
      if (row.getElementsByClassName("level01").isNotEmpty ||
          row.getElementsByClassName("level02").isNotEmpty) {
        continue;
      }

      // All exam rows contain cells with the tbdata class.
      // If there are none continue with the next row
      var tbdata = row.getElementsByClassName("tbdata");
      if (tbdata.length < 4) continue;

      exams.add(
        Exam(
          trimAndEscapeString(tbdata[1].innerHtml),
          ExamGrade.fromString(trimAndEscapeString(tbdata[3].innerHtml)),
          trimAndEscapeString(tbdata[0].innerHtml),
        ),
      );
    }

    return exams;
  }
}
