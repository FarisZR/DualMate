import 'package:dualmate/schedule/model/schedule.dart';

class ScheduleQueryResult {
  final Schedule schedule;
  final List<ParseError> errors;

  bool get hasError => errors.isNotEmpty;

  /// False when a whole requested range could not be read, so the schedule
  /// lacks entries the source still has.
  bool get isComplete => !errors.any((error) => error.missingRange);

  ScheduleQueryResult(this.schedule, this.errors);
}

class ParseError {
  final String object;
  final String trace;
  final bool missingRange;

  /// A single event could not be read; the rest of the range is intact.
  ParseError(Object object, StackTrace trace)
    : object = object.toString(),
      trace = trace.toString(),
      missingRange = false;

  /// A whole week, month or page could not be read.
  ParseError.missingRange(Object object, StackTrace trace)
    : object = object.toString(),
      trace = trace.toString(),
      missingRange = true;
}
