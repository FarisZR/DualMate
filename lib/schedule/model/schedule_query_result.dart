import 'package:dualmate/common/logging/diagnostic_exception_filter.dart';
import 'package:dualmate/schedule/model/schedule.dart';

class ScheduleQueryResult {
  final Schedule schedule;
  final List<ParseError> errors;
  final Set<String> _incompleteSources;
  final String? browserFallbackUrl;

  bool get hasError => errors.isNotEmpty || _incompleteSources.isNotEmpty;

  bool get affectsRequestedSchedule =>
      _incompleteSources.isNotEmpty ||
      errors.any((error) => error._scope != _ParseScope.outside);

  /// False when a whole requested range could not be read, so the schedule
  /// lacks entries the source still has.
  bool get isComplete =>
      _incompleteSources.isEmpty && !errors.any((error) => error.missingRange);

  /// Sources whose range could not be read. `null` means at least one missing
  /// range cannot be attributed to a source, so every source counts as failed.
  Set<String>? get failedSourceIdentities =>
      _incompleteSources.isNotEmpty || isComplete ? _incompleteSources : null;

  ScheduleQueryResult(
    this.schedule,
    this.errors, {
    Set<String> incompleteSources = const {},
    this.browserFallbackUrl,
  }) : _incompleteSources = Set.unmodifiable(incompleteSources);

  ScheduleQueryResult withSchedule(Schedule schedule) => ScheduleQueryResult(
    schedule,
    errors,
    incompleteSources: _incompleteSources,
    browserFallbackUrl: browserFallbackUrl,
  );
}

enum _ParseScope { event, range, outside }

class ParseError {
  final String object;
  final String trace;
  final bool shouldReport;
  final _ParseScope _scope;

  bool get missingRange => _scope == _ParseScope.range;

  /// A single event could not be read; the rest of the range is intact.
  ParseError(Object object, StackTrace trace)
    : this._fromException(object, trace, _ParseScope.event);

  /// A whole week, month or page could not be read.
  ParseError.missingRange(Object object, StackTrace trace)
    : this._fromException(object, trace, _ParseScope.range);

  ParseError._fromException(Object object, StackTrace trace, this._scope)
    : object = object.toString(),
      trace = trace.toString(),
      shouldReport = !shouldSuppressDiagnosticsException(object);

  const ParseError._(this.object, this.trace, this.shouldReport, this._scope);

  /// The same error for a page that lies outside the requested range.
  ParseError outsideRequestedRange() =>
      ParseError._(object, trace, shouldReport, _ParseScope.outside);
}
