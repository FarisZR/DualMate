import 'package:dualmate/common/util/service_request_failed.dart';
import 'dart:async';

import 'package:dualmate/common/logging/crash_reporting.dart'
    as crash_reporting;
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import '../../schedule_test_data.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:dualmate/schedule/ui/viewmodels/weekly_schedule_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final initialize in [true, false]) {
    test(
      'a cache read cannot outlive source removal (initializing: $initialize)',
      () async {
        final provider = _BlockingCachedScheduleProvider();
        final sources = FakeScheduleSourceProvider();
        final model = WeeklyScheduleViewModel(
          provider,
          sources,
          nowProvider: () => DateTime(2026, 2, 10),
        );
        addTearDown(model.dispose);
        if (!initialize) await model.initialize();
        final start = DateTime(2026, 2, 16);
        provider.pending = Completer<Schedule>();
        final read = initialize
            ? model.initialize()
            : model.prefetchWeek(start, start.add(const Duration(days: 7)));
        await Future<void>.delayed(Duration.zero);
        sources.emitSourceChanged(valid: false);
        provider.pending!.complete(
          Schedule.fromList([_entry(start, 'REMOVED_SOURCE')]),
        );
        await read;

        expect(model.weekSchedule, isNull);
        expect(
          model.getCachedWeek(start, start.add(const Duration(days: 7))),
          isNull,
        );
      },
    );
  }

  for (final paging in [false, true]) {
    test(
      'removing the final source clears visible and cached weeks (paging: $paging)',
      () async {
        final start = DateTime(2026, 2, 9);
        final provider = _CountingScheduleProvider([
          _entry(start, 'REMOVED_SOURCE'),
          _entry(start.add(const Duration(days: 7)), 'NEXT_WEEK'),
        ]);
        final sources = FakeScheduleSourceProvider();
        final model = WeeklyScheduleViewModel(
          provider,
          sources,
          nowProvider: () => DateTime(2026, 2, 10),
        );
        addTearDown(model.dispose);
        await model.initialize();
        expect(model.weekSchedule!.entries, isNotEmpty);
        if (paging) model.beginVisiblePaging();

        var weekScheduleNotifications = 0;
        model.addListener(
          (_) => weekScheduleNotifications += 1,
          const ['weekSchedule'],
        );

        sources.emitSourceChanged(valid: false);

        expect(model.weekSchedule, isNull);
        expect(weekScheduleNotifications, 1);
        expect(
          model.getCachedWeek(start, start.add(const Duration(days: 7))),
          isNull,
        );
        if (paging)
          model.endVisiblePaging(model.currentDateStart, model.currentDateEnd);
        expect(model.weekSchedule, isNull);
        expect(weekScheduleNotifications, 1);
        expect(provider.updatedScheduleRequests, 0);
      },
    );
  }

  test(
    'a refresh completing after final-source removal cannot restore lessons',
    () async {
      final provider = _BlockingCountingScheduleProvider();
      final sources = FakeScheduleSourceProvider();
      final model = WeeklyScheduleViewModel(
        provider,
        sources,
        nowProvider: () => DateTime(2026, 2, 10),
      );
      addTearDown(model.dispose);
      await model.initialize();
      unawaited(model.refreshVisibleWeek());
      await provider.waitForRequestCount(1);

      var weekScheduleNotifications = 0;
      model.addListener(
        (_) => weekScheduleNotifications += 1,
        const ['weekSchedule'],
      );

      sources.emitSourceChanged(valid: false);
      provider.completeNext(
        ScheduleQueryResult(
          Schedule.fromList([_entry(DateTime(2026, 2, 9), 'REMOVED_SOURCE')]),
          const [],
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(model.weekSchedule, isNull);
      expect(weekScheduleNotifications, 0);
      expect(model.isUpdating, isFalse);
      expect(model.updateFailed, isFalse);
    },
  );

  test('cache-only preparation never starts a network refresh', () async {
    final provider = _CountingScheduleProvider(<ScheduleEntry>[
      _entry(DateTime(2026, 2, 9), 'CACHED'),
    ]);
    final sourceProvider = FakeScheduleSourceProvider();
    final viewModel = WeeklyScheduleViewModel(
      provider,
      sourceProvider,
      nowProvider: () => DateTime(2026, 2, 10),
    );
    addTearDown(viewModel.dispose);

    await viewModel.prepareCachedSchedule();

    expect(provider.updatedScheduleRequests, 0);
    expect(
      viewModel.weekSchedule?.entries.map((entry) => entry.title),
      contains('Course_CACHED'),
    );
  });

  test(
    'initialize reuses the memory-cached week prepared before startup',
    () async {
      final provider = _CountingScheduleProvider(<ScheduleEntry>[
        _entry(DateTime(2026, 2, 9), 'CACHED'),
      ]);
      final sourceProvider = FakeScheduleSourceProvider();
      final viewModel = WeeklyScheduleViewModel(
        provider,
        sourceProvider,
        nowProvider: () => DateTime(2026, 2, 10),
      );
      addTearDown(viewModel.dispose);

      await viewModel.prepareCachedSchedule();
      expect(provider.cachedScheduleRequests, 1);

      await viewModel.initialize();

      expect(provider.cachedScheduleRequests, 1);
      expect(viewModel.initializeFailed, isFalse);
      expect(
        viewModel.weekSchedule?.entries.map((entry) => entry.title),
        contains('Course_CACHED'),
      );
    },
  );

  test(
    'prepareCachedSchedule ignores late cache results after disposal or week selection',
    () async {
      final disposedProvider = _BlockingCachedScheduleProvider()
        ..pending = Completer<Schedule>();
      final disposedModel = WeeklyScheduleViewModel(
        disposedProvider,
        FakeScheduleSourceProvider(),
        nowProvider: () => DateTime(2026, 2, 10),
      );
      final disposedPrepare = disposedModel.prepareCachedSchedule();
      await Future<void>.delayed(Duration.zero);
      disposedModel.dispose();
      disposedProvider.pending!.complete(
        Schedule.fromList([_entry(DateTime(2026, 2, 9), 'LATE_DISPOSED')]),
      );
      await disposedPrepare;
      expect(disposedModel.weekSchedule, isNull);

      final selectedProvider = _BlockingCachedScheduleProvider();
      final selectedModel = WeeklyScheduleViewModel(
        selectedProvider,
        FakeScheduleSourceProvider(),
        nowProvider: () => DateTime(2026, 2, 10),
      );
      addTearDown(selectedModel.dispose);
      final initialRead = Completer<Schedule>();
      selectedProvider.pending = initialRead;
      final prepare = selectedModel.prepareCachedSchedule();
      await Future<void>.delayed(Duration.zero);

      final nextWeekStart = DateTime(2026, 2, 16);
      selectedProvider.pending = null;
      await selectedModel.openWeekContaining(nextWeekStart);
      initialRead.complete(
        Schedule.fromList([_entry(DateTime(2026, 2, 9), 'STALE_INITIAL')]),
      );
      await prepare;

      expect(selectedModel.currentDateStart, nextWeekStart);
      expect(
        selectedModel.weekSchedule?.entries.map((entry) => entry.title),
        isNot(contains('Course_STALE_INITIAL')),
      );
    },
  );

  test(
    'initialize marks initializeFailed when cached schedule read throws',
    () async {
      final provider = _BlockingCachedScheduleProvider()
        ..pending = Completer<Schedule>();
      final sourceProvider = FakeScheduleSourceProvider();
      final viewModel = WeeklyScheduleViewModel(
        provider,
        sourceProvider,
        nowProvider: () => DateTime(2026, 2, 10),
      );
      addTearDown(viewModel.dispose);

      final init = viewModel.initialize();
      await Future<void>.delayed(Duration.zero);
      provider.pending!.completeError(StateError('cache read failed'));
      await init;

      expect(viewModel.initializeFailed, isTrue);
    },
  );

  test(
    'background range refresh keeps the currently visible week anchored',
    () async {
      final entries = <ScheduleEntry>[
        _entry(DateTime(2026, 2, 9), 'Mon'),
        _entry(DateTime(2026, 2, 10), 'Tue'),
        _entry(DateTime(2026, 2, 16), 'Mon'),
        _entry(DateTime(2026, 2, 17), 'Tue'),
        _entry(DateTime(2026, 2, 23), 'Mon'),
      ];
      final provider = _FakeScheduleProvider(entries);
      final sourceProvider = FakeScheduleSourceProvider();
      final viewModel = WeeklyScheduleViewModel(provider, sourceProvider);

      final visibleWeekStart = DateTime(2026, 2, 9);
      final visibleWeekEnd = DateTime(2026, 2, 16);

      await viewModel.updateSchedule(
        visibleWeekStart,
        visibleWeekEnd,
        force: true,
      );

      expect(provider.origins, [ScheduleRefreshOrigin.userBrowsing]);

      expect(viewModel.currentDateStart, visibleWeekStart);
      expect(viewModel.currentDateEnd, visibleWeekEnd);

      final widgetRefreshStart = DateTime(2026, 2, 10);
      final widgetRefreshEnd = DateTime(2026, 2, 24);

      await viewModel.updateSchedule(
        widgetRefreshStart,
        widgetRefreshEnd,
        force: true,
        applyToVisibleState: false,
      );

      expect(
        provider.origins.last,
        ScheduleRefreshOrigin.foregroundMaintenance,
      );

      expect(viewModel.currentDateStart, visibleWeekStart);
      expect(viewModel.currentDateEnd, visibleWeekEnd);
      expect(viewModel.currentDateStart.weekday, DateTime.monday);

      await viewModel.openWeekContaining(
        viewModel.currentDateStart.add(const Duration(days: 7)),
      );
      expect(viewModel.currentDateStart.weekday, DateTime.monday);
    },
  );

  test(
    'midweek background refresh keeps previous weekdays in visible schedule',
    () async {
      var nowValue = DateTime(2026, 2, 11, 11, 0); // Wednesday
      final entries = <ScheduleEntry>[
        _entry(DateTime(2026, 2, 9), 'MONDAY_PREVIOUS'),
        _entry(DateTime(2026, 2, 10), 'TUESDAY_PREVIOUS'),
        _entry(DateTime(2026, 2, 11), 'WEDNESDAY_TODAY'),
      ];
      final provider = _FakeScheduleProvider(entries);
      final sourceProvider = FakeScheduleSourceProvider();
      final viewModel = WeeklyScheduleViewModel(
        provider,
        sourceProvider,
        nowProvider: () => nowValue,
      );

      final visibleWeekStart = DateTime(2026, 2, 9);
      final visibleWeekEnd = DateTime(2026, 2, 16);
      await viewModel.updateSchedule(
        visibleWeekStart,
        visibleWeekEnd,
        force: true,
      );

      final titlesBefore = viewModel.weekSchedule!.entries
          .map((entry) => entry.title)
          .toList();
      expect(titlesBefore, contains('Course_MONDAY_PREVIOUS'));
      expect(titlesBefore, contains('Course_TUESDAY_PREVIOUS'));

      await viewModel.refreshWidgetRangeInBackground();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(viewModel.currentDateStart, visibleWeekStart);
      expect(viewModel.currentDateEnd, visibleWeekEnd);
      expect(viewModel.currentDateStart.weekday, DateTime.monday);

      final titlesAfter = viewModel.weekSchedule!.entries
          .map((entry) => entry.title)
          .toList();
      expect(titlesAfter, contains('Course_MONDAY_PREVIOUS'));
      expect(titlesAfter, contains('Course_TUESDAY_PREVIOUS'));
    },
  );

  test('visible range updates still replace the current week window', () async {
    final entries = <ScheduleEntry>[
      _entry(DateTime(2026, 2, 9), 'Mon'),
      _entry(DateTime(2026, 2, 10), 'Tue'),
      _entry(DateTime(2026, 2, 16), 'Mon'),
    ];
    final provider = _FakeScheduleProvider(entries);
    final sourceProvider = FakeScheduleSourceProvider();
    final viewModel = WeeklyScheduleViewModel(provider, sourceProvider);

    final initialStart = DateTime(2026, 2, 9);
    final initialEnd = DateTime(2026, 2, 16);
    await viewModel.updateSchedule(initialStart, initialEnd, force: true);

    final updatedStart = DateTime(2026, 2, 10);
    final updatedEnd = DateTime(2026, 2, 24);
    await viewModel.updateSchedule(updatedStart, updatedEnd, force: true);

    expect(viewModel.currentDateStart, updatedStart);
    expect(viewModel.currentDateEnd, updatedEnd);
  });

  test(
    'switching back to a recently fetched week does not refetch immediately',
    () async {
      var nowValue = DateTime(2026, 2, 9, 8, 0);
      final entries = <ScheduleEntry>[
        _entry(DateTime(2026, 2, 9), 'Mon_A'),
        _entry(DateTime(2026, 2, 16), 'Mon_B'),
      ];
      final provider = _CountingScheduleProvider(entries);
      final sourceProvider = FakeScheduleSourceProvider();
      final viewModel = WeeklyScheduleViewModel(
        provider,
        sourceProvider,
        nowProvider: () => nowValue,
      );

      final weekAStart = DateTime(2026, 2, 9);
      final weekAEnd = DateTime(2026, 2, 16);
      final weekBStart = DateTime(2026, 2, 16);
      final weekBEnd = DateTime(2026, 2, 23);

      await viewModel.updateSchedule(weekAStart, weekAEnd, force: true);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(provider.updatedScheduleRequests, 1);

      nowValue = nowValue.add(const Duration(seconds: 2));
      await viewModel.updateSchedule(weekBStart, weekBEnd, force: true);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(provider.updatedScheduleRequests, 2);

      nowValue = nowValue.add(const Duration(seconds: 2));
      await viewModel.updateSchedule(weekAStart, weekAEnd);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(provider.updatedScheduleRequests, 2);
    },
  );

  test(
    'isUpdating stays true while visible background refresh is in flight',
    () async {
      final provider = _BlockingScheduleProvider();
      final sourceProvider = FakeScheduleSourceProvider();
      final viewModel = WeeklyScheduleViewModel(provider, sourceProvider);

      final weekStart = DateTime(2026, 2, 9);
      final weekEnd = DateTime(2026, 2, 16);

      await viewModel.updateSchedule(weekStart, weekEnd, force: true);
      expect(viewModel.isUpdating, isTrue);

      provider.complete(ScheduleQueryResult(Schedule(), const []));
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(viewModel.isUpdating, isFalse);
    },
  );

  test('refreshVisibleWeek awaits network refresh before completing', () async {
    final provider = _BlockingScheduleProvider();
    final sourceProvider = FakeScheduleSourceProvider();
    final viewModel = WeeklyScheduleViewModel(provider, sourceProvider);

    final weekStart = DateTime(2026, 2, 9);
    final weekEnd = DateTime(2026, 2, 16);

    viewModel.currentDateStart = weekStart;
    viewModel.currentDateEnd = weekEnd;

    var refreshCompleted = false;
    final refreshFuture = viewModel.refreshVisibleWeek().then((_) {
      refreshCompleted = true;
    });

    // Let microtasks run but the blocking provider hasn't completed yet.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(
      refreshCompleted,
      isFalse,
      reason:
          'refreshVisibleWeek should not complete until network '
          'request finishes',
    );

    // Now complete the network request.
    provider.complete(ScheduleQueryResult(Schedule(), const []));
    await refreshFuture;
    expect(refreshCompleted, isTrue);
  });

  test('refreshVisibleWeek forces fetch even when cache is fresh', () async {
    final entries = <ScheduleEntry>[_entry(DateTime(2026, 2, 9), 'Mon')];
    final provider = _CountingScheduleProvider(entries);
    final sourceProvider = FakeScheduleSourceProvider();
    final viewModel = WeeklyScheduleViewModel(provider, sourceProvider);

    final weekStart = DateTime(2026, 2, 9);
    final weekEnd = DateTime(2026, 2, 16);

    // Initial load populates cache and marks window as fresh.
    await viewModel.updateSchedule(weekStart, weekEnd, force: true);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(provider.updatedScheduleRequests, 1);

    viewModel.currentDateStart = weekStart;
    viewModel.currentDateEnd = weekEnd;

    // Pull-to-refresh should fetch again even though cache is fresh.
    await viewModel.refreshVisibleWeek();
    expect(
      provider.updatedScheduleRequests,
      2,
      reason: 'pull-to-refresh must bypass staleness gate',
    );
  });

  test(
    'refreshVisibleWeek suppresses expected connectivity query failures',
    () async {
      final originalReporter = crash_reporting.reportExceptionImpl;
      final reportedErrors = <Object>[];
      crash_reporting.reportExceptionImpl = (error, trace) async {
        reportedErrors.add(error);
      };
      addTearDown(() {
        crash_reporting.reportExceptionImpl = originalReporter;
      });

      final provider = _ThrowingUpdateScheduleProvider(
        ScheduleQueryFailedException(
          ServiceRequestFailed('Http request failed!'),
        ),
      );
      final sourceProvider = FakeScheduleSourceProvider();
      final viewModel = WeeklyScheduleViewModel(provider, sourceProvider);
      addTearDown(viewModel.dispose);

      viewModel.currentDateStart = DateTime(2026, 2, 9);
      viewModel.currentDateEnd = DateTime(2026, 2, 16);

      await viewModel.refreshVisibleWeek();

      expect(viewModel.updateFailed, isTrue);
      expect(reportedErrors, isEmpty);
    },
  );

  test('refreshVisibleWeek reports unexpected update failures', () async {
    final originalReporter = crash_reporting.reportExceptionImpl;
    final reportedErrors = <Object>[];
    crash_reporting.reportExceptionImpl = (error, trace) async {
      reportedErrors.add(error);
    };
    addTearDown(() {
      crash_reporting.reportExceptionImpl = originalReporter;
    });

    final failure = StateError('cache write failed');
    final provider = _ThrowingUpdateScheduleProvider(failure);
    final sourceProvider = FakeScheduleSourceProvider();
    final viewModel = WeeklyScheduleViewModel(provider, sourceProvider);
    addTearDown(viewModel.dispose);

    viewModel.currentDateStart = DateTime(2026, 2, 9);
    viewModel.currentDateEnd = DateTime(2026, 2, 16);

    await viewModel.refreshVisibleWeek();

    expect(viewModel.updateFailed, isTrue);
    expect(reportedErrors, <Object>[failure]);
  });

  test(
    'concurrent same-window forced refreshes share one provider update',
    () async {
      final provider = _BlockingCountingScheduleProvider();
      final sourceProvider = FakeScheduleSourceProvider();
      final viewModel = WeeklyScheduleViewModel(
        provider,
        sourceProvider,
        nowProvider: () => DateTime(2026, 2, 10, 10),
      );
      addTearDown(viewModel.dispose);

      final weekStart = DateTime(2026, 2, 9);
      final weekEnd = DateTime(2026, 2, 16);

      unawaited(viewModel.updateSchedule(weekStart, weekEnd, force: true));
      await provider.waitForRequestCount(1);

      final duplicateRefresh = viewModel.updateSchedule(
        weekStart,
        weekEnd,
        force: true,
        awaitRefresh: true,
      );

      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(provider.updatedScheduleRequests, 1);

      provider.completeNext(ScheduleQueryResult(Schedule(), const []));
      await duplicateRefresh;

      expect(provider.updatedScheduleRequests, 1);
    },
  );

  test(
    'startup-style visible initial refresh deduplicates same-window refresh',
    () async {
      final provider = _BlockingCountingScheduleProvider();
      final sourceProvider = FakeScheduleSourceProvider();
      final viewModel = WeeklyScheduleViewModel(
        provider,
        sourceProvider,
        nowProvider: () => DateTime(2026, 2, 10, 10),
      );
      addTearDown(viewModel.dispose);

      final weekStart = DateTime(2026, 2, 9);
      final weekEnd = DateTime(2026, 2, 16);

      await viewModel.openWeekContaining(weekStart);
      await provider.waitForRequestCount(1);

      final duplicateRefresh = viewModel.updateSchedule(
        weekStart,
        weekEnd,
        force: true,
        awaitRefresh: true,
      );

      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(provider.updatedScheduleRequests, 1);

      provider.completeNext(ScheduleQueryResult(Schedule(), const []));
      await duplicateRefresh;

      expect(provider.updatedScheduleRequests, 1);
    },
  );

  test('source changes do not reuse stale same-window refreshes', () async {
    final provider = _BlockingCountingScheduleProvider();
    final sourceProvider = FakeScheduleSourceProvider();
    final viewModel = WeeklyScheduleViewModel(
      provider,
      sourceProvider,
      nowProvider: () => DateTime(2026, 2, 10, 10),
    );
    addTearDown(viewModel.dispose);

    final weekStart = DateTime(2026, 2, 9);
    final weekEnd = DateTime(2026, 2, 16);

    await viewModel.initialize();
    unawaited(viewModel.updateSchedule(weekStart, weekEnd, force: true));
    await provider.waitForRequestCount(1);

    sourceProvider.emitSourceChanged();
    await provider.waitForRequestCount(2);

    provider.completeNext(
      ScheduleQueryResult(
        Schedule.fromList([_entry(weekStart, 'OLD_SOURCE')]),
        const [],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 30));

    final titlesAfterOldSourceCompletes = viewModel.weekSchedule?.entries
        .map((entry) => entry.title)
        .toList();
    expect(titlesAfterOldSourceCompletes, isNot(contains('Course_OLD_SOURCE')));

    provider.completeNext(
      ScheduleQueryResult(
        Schedule.fromList([_entry(weekStart, 'NEW_SOURCE')]),
        const [],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(
      viewModel.weekSchedule?.entries.map((entry) => entry.title),
      contains('Course_NEW_SOURCE'),
    );
  });

  test(
    'different-window forced refreshes still launch independently',
    () async {
      final provider = _BlockingCountingScheduleProvider();
      final sourceProvider = FakeScheduleSourceProvider();
      final viewModel = WeeklyScheduleViewModel(provider, sourceProvider);
      addTearDown(viewModel.dispose);

      final weekAStart = DateTime(2026, 2, 9);
      final weekAEnd = DateTime(2026, 2, 16);
      final weekBStart = DateTime(2026, 2, 16);
      final weekBEnd = DateTime(2026, 2, 23);

      unawaited(viewModel.updateSchedule(weekAStart, weekAEnd, force: true));
      await provider.waitForRequestCount(1);

      unawaited(viewModel.updateSchedule(weekBStart, weekBEnd, force: true));
      await provider.waitForRequestCount(2);

      expect(provider.updatedScheduleRequests, 2);

      provider.completeAll(ScheduleQueryResult(Schedule(), const []));
    },
  );
}

ScheduleEntry _entry(DateTime start, String suffix) {
  return ScheduleEntry(
    start: DateTime(start.year, start.month, start.day, 9),
    end: DateTime(start.year, start.month, start.day, 10),
    title: 'Course_$suffix',
    details: 'Lecture',
    professor: 'Prof',
    room: 'R1',
    type: ScheduleEntryType.Class,
  );
}

class _FakeScheduleProvider with StubRenameScheduleProvider {
  final List<ScheduleEntry> _entries;
  final List<ScheduleRefreshOrigin> origins = <ScheduleRefreshOrigin>[];

  _FakeScheduleProvider(this._entries);

  @override
  Future<Schedule> getCachedSchedule(DateTime start, DateTime end) async {
    return _trim(start, end);
  }

  @override
  Future<ScheduleQueryResult> getUpdatedSchedule(
    DateTime start,
    DateTime end,
    CancellationToken cancellationToken, {
    ScheduleRefreshOrigin origin = ScheduleRefreshOrigin.userBrowsing,
  }) async {
    origins.add(origin);
    return ScheduleQueryResult(_trim(start, end), const []);
  }

  @override
  Future<DateTime?> getLastQueryTimeForWindow(
    DateTime start,
    DateTime end,
  ) async {
    return null;
  }

  Schedule _trim(DateTime start, DateTime end) {
    final entries = _entries.where((entry) {
      return start.isBefore(entry.end) && end.isAfter(entry.start);
    }).toList();
    return Schedule.fromList(entries);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnsupportedError('Unexpected ScheduleProvider call: $invocation');
  }
}

class _CountingScheduleProvider extends _FakeScheduleProvider {
  int cachedScheduleRequests = 0;
  int updatedScheduleRequests = 0;

  _CountingScheduleProvider(super.entries);

  @override
  Future<Schedule> getCachedSchedule(DateTime start, DateTime end) {
    cachedScheduleRequests += 1;
    return super.getCachedSchedule(start, end);
  }

  @override
  Future<ScheduleQueryResult> getUpdatedSchedule(
    DateTime start,
    DateTime end,
    CancellationToken cancellationToken, {
    ScheduleRefreshOrigin origin = ScheduleRefreshOrigin.userBrowsing,
  }) async {
    updatedScheduleRequests += 1;
    return super.getUpdatedSchedule(
      start,
      end,
      cancellationToken,
      origin: origin,
    );
  }
}

class _BlockingCachedScheduleProvider extends _FakeScheduleProvider {
  _BlockingCachedScheduleProvider() : super([]);
  Completer<Schedule>? pending;

  @override
  Future<Schedule> getCachedSchedule(DateTime start, DateTime end) =>
      pending?.future ?? super.getCachedSchedule(start, end);
}

class _BlockingScheduleProvider extends _FakeScheduleProvider {
  final Completer<ScheduleQueryResult> _updatedScheduleCompleter =
      Completer<ScheduleQueryResult>();

  _BlockingScheduleProvider() : super(const <ScheduleEntry>[]);

  @override
  Future<ScheduleQueryResult> getUpdatedSchedule(
    DateTime start,
    DateTime end,
    CancellationToken cancellationToken, {
    ScheduleRefreshOrigin origin = ScheduleRefreshOrigin.userBrowsing,
  }) {
    origins.add(origin);
    return _updatedScheduleCompleter.future;
  }

  void complete(ScheduleQueryResult result) {
    if (_updatedScheduleCompleter.isCompleted) {
      return;
    }
    _updatedScheduleCompleter.complete(result);
  }
}

class _BlockingCountingScheduleProvider extends _FakeScheduleProvider {
  final List<Completer<ScheduleQueryResult>> _pendingRequests =
      <Completer<ScheduleQueryResult>>[];
  final List<_RequestCountWaiter> _requestCountWaiters =
      <_RequestCountWaiter>[];
  int updatedScheduleRequests = 0;

  _BlockingCountingScheduleProvider() : super(const <ScheduleEntry>[]);

  @override
  Future<ScheduleQueryResult> getUpdatedSchedule(
    DateTime start,
    DateTime end,
    CancellationToken cancellationToken, {
    ScheduleRefreshOrigin origin = ScheduleRefreshOrigin.userBrowsing,
  }) {
    updatedScheduleRequests += 1;
    origins.add(origin);
    final completer = Completer<ScheduleQueryResult>();
    _pendingRequests.add(completer);
    _completeSatisfiedWaiters();
    return completer.future;
  }

  Future<void> waitForRequestCount(int count) async {
    if (updatedScheduleRequests >= count) {
      return;
    }
    final completer = Completer<void>();
    _requestCountWaiters.add(_RequestCountWaiter(count, completer));
    await completer.future;
  }

  void completeNext(ScheduleQueryResult result) {
    if (_pendingRequests.isEmpty) {
      return;
    }
    final completer = _pendingRequests.removeAt(0);
    if (!completer.isCompleted) {
      completer.complete(result);
    }
  }

  void completeAll(ScheduleQueryResult result) {
    while (_pendingRequests.isNotEmpty) {
      completeNext(result);
    }
  }

  void _completeSatisfiedWaiters() {
    for (final waiter in List<_RequestCountWaiter>.from(_requestCountWaiters)) {
      if (updatedScheduleRequests >= waiter.count) {
        if (!waiter.completer.isCompleted) {
          waiter.completer.complete();
        }
        _requestCountWaiters.remove(waiter);
      }
    }
  }
}

class _ThrowingUpdateScheduleProvider extends _FakeScheduleProvider {
  final Object error;

  _ThrowingUpdateScheduleProvider(this.error) : super(const <ScheduleEntry>[]);

  @override
  Future<ScheduleQueryResult> getUpdatedSchedule(
    DateTime start,
    DateTime end,
    CancellationToken cancellationToken, {
    ScheduleRefreshOrigin origin = ScheduleRefreshOrigin.userBrowsing,
  }) async {
    origins.add(origin);
    throw error;
  }
}

class _RequestCountWaiter {
  final int count;
  final Completer<void> completer;

  _RequestCountWaiter(this.count, this.completer);
}
