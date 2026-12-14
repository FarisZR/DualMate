import 'package:dualmate/common/util/service_request_failed.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';

/// Queries each timetable independently so a partial outage never looks like
/// classes were deleted. A query with no responding source keeps its failure.
class CombinedScheduleSource implements ScheduleSource {
  static const _perSourceTimeout = Duration(seconds: 45);
  final Map<String, ScheduleSource> _sources;

  CombinedScheduleSource(Map<String, ScheduleSource> sources)
    : _sources = Map.unmodifiable(sources);

  @override
  bool canQuery() => _sources.values.any((source) => source.canQuery());

  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? token,
  ]) async {
    token?.throwIfCancelled();
    final queryable = {
      for (final entry in _sources.entries)
        if (entry.value.canQuery()) entry.key: entry.value,
    };
    if (queryable.isEmpty) {
      throw ScheduleQueryFailedException(
        StateError('Invalid timetable configuration'),
      );
    }
    final incomplete = _sources.keys.toSet()..removeAll(queryable.keys);

    final children = {for (final id in queryable.keys) id: CancellationToken()};
    token?.setCancellationCallback(() {
      for (final child in children.values) {
        if (!child.isCancelled()) child.cancel();
      }
    });
    try {
      final outcomes = await Future.wait([
        for (final source in queryable.entries)
          _querySource(
            source.key,
            source.value,
            from,
            to,
            children[source.key]!,
            useTimeout: queryable.length > 1,
          ),
      ]);
      token?.throwIfCancelled();
      final responses = outcomes.whereType<_SourceResponse>();
      if (responses.isEmpty) {
        final firstFailure = outcomes.whereType<_SourceFailure>().first;
        Error.throwWithStackTrace(firstFailure.error, firstFailure.trace);
      }

      final schedule = Schedule();
      final seen = <Record>{};
      final errors = <ParseError>[];
      String? browserFallbackUrl;
      incomplete.addAll(
        outcomes.whereType<_SourceFailure>().map((failure) => failure.id),
      );
      for (final response in responses) {
        final result = response.result;
        if (!result.isComplete) incomplete.add(response.id);
        if (result.affectsRequestedSchedule) {
          browserFallbackUrl ??= result.browserFallbackUrl;
        }
        errors.addAll(result.errors);
        schedule.urls.addAll(result.schedule.urls);
        for (final entry in result.schedule.entries) {
          final attributed = entry.copyWith(sourceIdentity: response.id);
          if (seen.add(attributed.keyWithoutId)) schedule.addEntry(attributed);
        }
      }
      return ScheduleQueryResult(
        schedule,
        errors,
        incompleteSources: incomplete,
        browserFallbackUrl: browserFallbackUrl,
      );
    } finally {
      token?.setCancellationCallback(null);
    }
  }

  Future<_SourceOutcome> _querySource(
    String id,
    ScheduleSource source,
    DateTime from,
    DateTime to,
    CancellationToken token, {
    required bool useTimeout,
  }) async {
    try {
      var query = source.querySchedule(from, to, token);
      if (useTimeout) {
        query = query.timeout(
          _perSourceTimeout,
          onTimeout: () {
            if (!token.isCancelled()) token.cancel();
            throw ScheduleQueryFailedException(
              ServiceRequestFailed('Timetable did not respond'),
            );
          },
        );
      }
      return _SourceResponse(id, await query);
    } on OperationCancelledException {
      rethrow;
    } catch (error, trace) {
      return _SourceFailure(id, error, trace);
    }
  }
}

sealed class _SourceOutcome {
  final String id;

  const _SourceOutcome(this.id);
}

final class _SourceResponse extends _SourceOutcome {
  final ScheduleQueryResult result;

  const _SourceResponse(super.id, this.result);
}

final class _SourceFailure extends _SourceOutcome {
  final Object error;
  final StackTrace trace;

  const _SourceFailure(super.id, this.error, this.trace);
}
