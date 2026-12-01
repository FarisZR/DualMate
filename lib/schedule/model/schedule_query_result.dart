import 'package:dualmate/schedule/model/schedule.dart';

class ScheduleQueryResult {
  final Schedule schedule;
  final List<ParseError> errors;

  bool get hasError => errors.isNotEmpty;

  /// False when a whole requested range could not be read, so the schedule
  /// lacks entries the source still has.
  bool get isComplete => !errors.any((error) => error.missingRange);

  /// Sources whose range could not be read. `null` means at least one missing
  /// range cannot be attributed to a source, so every source counts as failed.
  Set<String>? get failedSourceIdentities {
    final failed = <String>{};
    for (final error in errors) {
      if (!error.missingRange) continue;
      final identity = error.sourceIdentity;
      if (identity == null) return null;
      failed.add(identity);
    }
    return failed;
  }

  ScheduleQueryResult(this.schedule, this.errors);
}

class ParseError {
  final String object;
  final String trace;
  final bool missingRange;

  /// The timetable source that produced the error, when known.
  final String? sourceIdentity;

  /// A single event could not be read; the rest of the range is intact.
  ParseError(Object object, StackTrace trace)
    : object = object.toString(),
      trace = trace.toString(),
      missingRange = false,
      sourceIdentity = null;

  /// A whole week, month or page could not be read.
  ParseError.missingRange(Object object, StackTrace trace)
    : object = object.toString(),
      trace = trace.toString(),
      missingRange = true,
      sourceIdentity = null;

  const ParseError._(
    this.object,
    this.trace,
    this.missingRange,
    this.sourceIdentity,
  );

  /// The same error for a page that lies outside the requested range.
  ParseError outsideRequestedRange() =>
      ParseError._(object, trace, false, sourceIdentity);

  /// The same error attributed to the timetable source [identity].
  ParseError forSource(String identity) =>
      ParseError._(object, trace, missingRange, identity);
}
