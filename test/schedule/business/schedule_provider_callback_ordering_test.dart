import 'package:dualmate/common/logging/crash_reporting.dart'
    as crash_reporting;
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_information.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:flutter_test/flutter_test.dart';

import '../schedule_test_data.dart';

void main() {
  tearDown(() {
    crash_reporting.reportExceptionImpl =
        crash_reporting.reportExceptionToSentry;
  });

  test(
    'schedule entry changed callbacks run before updated callbacks',
    () async {
      final schedule = Schedule.fromList([
        ScheduleEntry(
          start: DateTime(2026, 2, 24, 9),
          end: DateTime(2026, 2, 24, 10),
          title: 'Math',
          details: 'Lecture',
          professor: 'Prof',
          room: 'A1',
          type: ScheduleEntryType.Class,
        ),
      ]);

      final provider = (await _openWithCoverage(_FakeScheduleSource(schedule)))
          .provider;

      final callbackOrder = <String>[];
      provider.addScheduleEntryChangedCallback((_, __) async {
        callbackOrder.add('changed');
      });
      provider.addScheduleUpdatedCallback((_, __, ___) async {
        callbackOrder.add('updated');
      });

      await provider.getUpdatedSchedule(
        DateTime(2026, 2, 24),
        DateTime(2026, 2, 25),
        CancellationToken(),
        origin: ScheduleRefreshOrigin.backgroundPeriodic,
      );

      expect(callbackOrder, ['changed', 'updated']);
    },
  );

  test(
    'attended refresh origins still invoke changed callbacks with origin',
    () async {
      final schedule = Schedule.fromList([
        ScheduleEntry(
          start: DateTime(2026, 2, 24, 9),
          end: DateTime(2026, 2, 24, 10),
          title: 'Math',
          details: 'Lecture',
          professor: 'Prof',
          room: 'A1',
          type: ScheduleEntryType.Class,
        ),
      ]);

      final provider = (await _openWithCoverage(_FakeScheduleSource(schedule)))
          .provider;

      final callbackOrder = <String>[];
      ScheduleRefreshOrigin? capturedOrigin;
      provider.addScheduleEntryChangedCallback((_, origin) async {
        callbackOrder.add('changed');
        capturedOrigin = origin;
      });
      provider.addScheduleUpdatedCallback((_, __, ___) async {
        callbackOrder.add('updated');
      });

      await provider.getUpdatedSchedule(
        DateTime(2026, 2, 24),
        DateTime(2026, 2, 25),
        CancellationToken(),
        origin: ScheduleRefreshOrigin.userBrowsing,
      );

      expect(callbackOrder, ['changed', 'updated']);
      expect(capturedOrigin, ScheduleRefreshOrigin.userBrowsing);
    },
  );

  test('persisted callbacks receive unfiltered entries while UI callbacks are filtered', () async {
    final schedule = Schedule.fromList([
      ScheduleEntry(
        start: DateTime(2026, 2, 24, 9),
        end: DateTime(2026, 2, 24, 10),
        title: 'Math',
        details: 'Lecture',
        professor: 'Prof',
        room: 'A1',
        type: ScheduleEntryType.Class,
      ),
    ]);
    final stack = await _openWithCoverage(
      _FakeScheduleSource(schedule),
      hidden: {'Math'},
    );
    final provider = stack.provider;
    Schedule? visible;
    provider.addScheduleUpdatedCallback((schedule, _, __) async {
      visible = schedule;
    });

    await provider.getUpdatedSchedule(
      DateTime(2026, 2, 24),
      DateTime(2026, 2, 25),
      CancellationToken(),
    );

    final persisted = await provider.getUnfilteredCachedSchedule(
      DateTime(2026, 2, 24),
      DateTime(2026, 2, 25),
    );
    expect(persisted.entries.map((entry) => entry.title), ['Math']);
    expect(visible?.entries, isEmpty);
  });

  test('schedule parse errors are reported through crash reporting', () async {
    final reportedErrors = <Object>[];
    final reportedTraces = <StackTrace>[];
    crash_reporting.reportExceptionImpl = (error, trace) async {
      reportedErrors.add(error);
      reportedTraces.add(trace);
    };

    final provider = (await _openWithCoverage(
      _FakeScheduleSource(
        Schedule(),
        errors: [
          ParseError('event could not be interpreted', StackTrace.current),
        ],
      ),
    )).provider;

    final result = await provider.getUpdatedSchedule(
      DateTime(2026, 1, 26),
      DateTime(2026, 2, 2),
      CancellationToken(),
    );

    expect(result.errors, hasLength(1));
    expect(reportedErrors, hasLength(1));
    expect(reportedErrors.single, isA<StateError>());
    expect(
      reportedErrors.single.toString(),
      contains('event could not be interpreted'),
    );
    expect(reportedTraces, hasLength(1));
  });
}

class _FakeScheduleSource implements ScheduleSource {
  final Schedule _schedule;
  final List<ParseError> _errors;

  _FakeScheduleSource(this._schedule, {List<ParseError> errors = const []})
    : _errors = errors;

  @override
  bool canQuery() => true;

  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? cancellationToken,
  ]) async {
    return ScheduleQueryResult(_schedule, _errors);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnsupportedError('Unexpected _FakeScheduleSource call: $invocation');
  }
}

/// Earlier coverage of the queried days, so new entries count as changes.
Future<ScheduleTestStack> _openWithCoverage(
  ScheduleSource remote, {
  Set<String> hidden = const {},
}) async {
  final stack = await ScheduleTestStack.open(remote, hidden: hidden);
  await insertScheduleRows(
    stack.access,
    const [],
    coverage: ScheduleQueryInformation(
      DateTime(2026, 1, 1),
      DateTime(2026, 4, 1),
      DateTime(2026, 1, 1),
    ),
  );
  return stack;
}
