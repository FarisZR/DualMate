import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';

/// Queries every timetable source independently.
///
/// A source that cannot be reached contributes no entries and a
/// [ParseError.missingRange] attributed to it, so healthy sources stay visible
/// while the result is never persisted as complete (a failed source never looks
/// like deleted lessons). Only when every source fails does the query throw.
class CombinedScheduleSource implements ScheduleSource {
  final Map<String, ScheduleSource> sources;
  CombinedScheduleSource(Map<String, ScheduleSource> sources)
    : sources = Map.unmodifiable(sources);
  @override
  bool canQuery() =>
      sources.isNotEmpty && sources.values.every((s) => s.canQuery());
  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? token,
  ]) async {
    if (!canQuery())
      throw ScheduleQueryFailedException(
        StateError('Invalid timetable configuration'),
      );
    token?.throwIfCancelled();
    final children = {for (final id in sources.keys) id: CancellationToken()};
    token?.setCancellationCallback(() {
      for (final child in children.values) child.cancel();
    });
    try {
      final outcomes = await Future.wait(
        sources.entries.map((source) async {
          try {
            final result = await source.value.querySchedule(
              from,
              to,
              children[source.key],
            );
            return _SourceOutcome.success(
              ScheduleQueryResult(
                result.schedule.copyWith(
                  entries: result.schedule.entries
                      .map((e) => e.copyWith(sourceIdentity: source.key))
                      .toList(),
                ),
                result.errors.map((e) => e.forSource(source.key)).toList(),
              ),
            );
          } on OperationCancelledException {
            rethrow;
          } catch (error, trace) {
            if (token?.isCancelled() ?? false) rethrow;
            return _SourceOutcome.failure(source.key, error, trace);
          }
        }),
      );
      token?.throwIfCancelled();
      if (outcomes.every((outcome) => outcome.result == null)) {
        // Nothing responded: keep the original failure so callers show the
        // offline state instead of an empty, incomplete week.
        final first = outcomes.first;
        Error.throwWithStackTrace(first.error!, first.trace!);
      }
      final results = [
        for (final outcome in outcomes)
          outcome.result ??
              ScheduleQueryResult(Schedule(), [
                ParseError.missingRange(
                  outcome.error!,
                  outcome.trace!,
                ).forSource(outcome.sourceIdentity),
              ]),
      ];
      final schedule = Schedule();
      final seen = <Record>{};
      for (final result in results) {
        schedule.urls.addAll(result.schedule.urls);
        for (final entry in result.schedule.entries) {
          // Match equalsWithIdIgnored without a quadratic scan of every
          // previously merged lesson on the UI isolate.
          final key = (
            entry.sourceIdentity,
            entry.start,
            entry.end,
            entry.title,
            entry.details,
            entry.professor,
            entry.room,
            entry.type,
          );
          if (seen.add(key)) schedule.addEntry(entry);
        }
      }
      return ScheduleQueryResult(
        schedule,
        results.expand((r) => r.errors).toList(),
      );
    } finally {
      token?.setCancellationCallback(null);
    }
  }
}

class _SourceOutcome {
  final String sourceIdentity;
  final ScheduleQueryResult? result;
  final Object? error;
  final StackTrace? trace;

  _SourceOutcome.success(ScheduleQueryResult this.result)
    : sourceIdentity = '',
      error = null,
      trace = null;

  _SourceOutcome.failure(this.sourceIdentity, Object this.error, this.trace)
    : result = null;
}
