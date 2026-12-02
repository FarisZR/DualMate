import 'dart:async';

import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:dualmate/schedule/ui/viewmodels/weekly_schedule_view_model.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final weekStart = DateTime(2027, 1, 4);

  WeeklyScheduleViewModel buildModel(_NetworkScheduleProvider provider) =>
      WeeklyScheduleViewModel(
        provider,
        _FakeScheduleSourceProvider(),
        nowProvider: () => DateTime(2026, 12, 1, 10),
      );

  test('an uncached week opened offline fills in after reconnecting', () {
    fakeAsync((async) {
      final provider = _NetworkScheduleProvider([_entry(weekStart, 'Math')]);
      final model = buildModel(provider);

      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(milliseconds: 200));

      expect(provider.fetches, 1);
      expect(model.visibleWeekLoadFailed, isTrue);

      // The old banner disappeared after 5 seconds and nothing retried.
      async.elapse(const Duration(seconds: 6));
      expect(model.visibleWeekLoadFailed, isTrue);
      final fetchesWhileOffline = provider.fetches;
      expect(fetchesWhileOffline, greaterThan(1));

      provider.online = true;
      async.elapse(const Duration(seconds: 31));

      expect(model.visibleWeekLoadFailed, isFalse);
      expect(model.weekSchedule!.entries.single.title, 'Math');

      final fetchesAfterSuccess = provider.fetches;
      async.elapse(const Duration(minutes: 2));
      expect(provider.fetches, fetchesAfterSuccess);
      model.dispose();
    });
  });

  test('retries back off and never queue more than one request', () {
    fakeAsync((async) {
      final provider = _NetworkScheduleProvider(const []);
      final model = buildModel(provider);

      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(minutes: 3));

      expect(provider.fetches, inInclusiveRange(6, 10));
      expect(provider.maxConcurrentFetches, 1);
      model.dispose();
    });
  });

  test('no retries in the background, immediate retry on return', () {
    fakeAsync((async) {
      final provider = _NetworkScheduleProvider([_entry(weekStart, 'Math')]);
      final model = buildModel(provider);

      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(milliseconds: 200));
      expect(model.visibleWeekLoadFailed, isTrue);

      model.setAppInForeground(false);
      final fetchesWhenPaused = provider.fetches;
      async.elapse(const Duration(minutes: 5));
      expect(provider.fetches, fetchesWhenPaused);

      provider.online = true;
      model.setAppInForeground(true);
      async.elapse(const Duration(milliseconds: 50));

      expect(provider.fetches, fetchesWhenPaused + 1);
      expect(model.visibleWeekLoadFailed, isFalse);
      model.dispose();
    });
  });

  test('leaving the failed week clears the notice and stops retrying it', () {
    fakeAsync((async) {
      final provider = _NetworkScheduleProvider(const []);
      final model = buildModel(provider);

      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(milliseconds: 200));
      expect(model.visibleWeekLoadFailed, isTrue);

      unawaited(model.openWeekContaining(DateTime(2026, 11, 30)));
      async.flushMicrotasks();
      expect(model.visibleWeekLoadFailed, isFalse);
      final oldWeekFetches = provider.requestedWeeks
          .where((date) => date == weekStart)
          .length;
      async.elapse(const Duration(minutes: 1));
      expect(
        provider.requestedWeeks.where((date) => date == weekStart),
        hasLength(oldWeekFetches),
      );
      model.dispose();
    });
  });

  test('leaving a cached week cancels its scheduled refresh', () {
    fakeAsync((async) {
      final provider = _NetworkScheduleProvider([])..online = true;
      provider._stored['$weekStart'] = Schedule.fromList([
        _entry(weekStart, 'Math'),
      ]);
      final model = buildModel(provider);
      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(milliseconds: 2400));

      provider.cacheDelay = const Duration(seconds: 1);
      unawaited(model.openWeekContaining(DateTime(2027, 1, 18)));
      async.elapse(const Duration(milliseconds: 200));

      expect(provider.fetches, 0);
      model.dispose();
    });
  });

  test('returning to a week keeps the latest refresh time', () {
    fakeAsync((async) {
      final provider = _NetworkScheduleProvider([])..online = true;
      final otherWeek = DateTime(2027, 1, 18);
      provider._stored['$weekStart'] = Schedule.fromList([
        _entry(weekStart, 'Math'),
      ]);
      provider._stored['$otherWeek'] = Schedule.fromList([
        _entry(otherWeek, 'Lab'),
      ]);
      provider.cacheDelay = const Duration(seconds: 1);
      final model = buildModel(provider);
      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(milliseconds: 100));

      provider.cacheDelay = Duration.zero;
      unawaited(model.openWeekContaining(otherWeek));
      async.flushMicrotasks();
      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(milliseconds: 2550));

      expect(provider.requestedWeeks, [weekStart]);
      model.dispose();
    });
  });

  test('reopening a previously fresh incomplete week restores recovery', () {
    fakeAsync((async) {
      final provider = _NetworkScheduleProvider([_entry(weekStart, 'Math')])
        ..online = true;
      final model = buildModel(provider);
      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(milliseconds: 200));
      expect(provider.requestedWeeks, [weekStart]);

      provider.incomplete = true;
      unawaited(model.refreshVisibleWeek());
      async.elapse(const Duration(milliseconds: 100));
      expect(model.visibleWeekIncomplete, isTrue);

      unawaited(model.openWeekContaining(DateTime(2027, 1, 25)));
      async.flushMicrotasks();
      expect(model.visibleWeekIncomplete, isFalse);
      unawaited(model.openWeekContaining(weekStart));
      async.flushMicrotasks();
      expect(model.visibleWeekIncomplete, isTrue);

      provider.incomplete = false;
      async.elapse(const Duration(seconds: 5));
      expect(provider.requestedWeeks, [weekStart, weekStart, weekStart]);
      expect(model.visibleWeekIncomplete, isFalse);
      model.dispose();
    });
  });

  test('reopening a week publishes the result of its in-flight refresh', () {
    fakeAsync((async) {
      final provider = _NetworkScheduleProvider([_entry(weekStart, 'Math')])
        ..online = true
        ..remoteDelay = const Duration(seconds: 1);
      provider._stored['$weekStart'] = Schedule.fromList([
        _entry(weekStart, 'Old class'),
      ]);
      final model = buildModel(provider);
      unawaited(model.openWeekContaining(weekStart));
      async.flushMicrotasks();
      unawaited(model.refreshVisibleWeek());
      async.flushMicrotasks();
      unawaited(model.openWeekContaining(weekStart));
      async.flushMicrotasks();
      expect(model.weekSchedule!.entries.single.title, 'Old class');

      async.elapse(const Duration(seconds: 3));
      expect(model.weekSchedule!.entries.single.title, 'Math');
      expect(provider.requestedWeeks, [weekStart]);
      model.dispose();
    });
  });

  test(
    'manual refresh starts new work when an earlier request was cancelled',
    () {
      fakeAsync((async) {
        final provider = _NetworkScheduleProvider([_entry(weekStart, 'Math')])
          ..online = true
          ..remoteDelay = const Duration(seconds: 5);
        final model = buildModel(provider);
        unawaited(model.openWeekContaining(weekStart));
        async.elapse(const Duration(milliseconds: 200));
        unawaited(model.refreshWidgetRangeInBackground());
        async.flushMicrotasks();

        unawaited(model.refreshVisibleWeek());
        async.flushMicrotasks();

        expect(
          provider.requestedWeeks.where((date) => date == weekStart),
          hasLength(2),
        );
        model.dispose();
      });
    },
  );

  test('an incomplete result is shown, retried, and announced once', () {
    fakeAsync((async) {
      final provider = _NetworkScheduleProvider([_entry(weekStart, 'Math')])
        ..online = true
        ..incomplete = true;
      final model = buildModel(provider);
      var notices = 0;
      model.setQueryFailedCallback((_, _) => notices++);

      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(milliseconds: 200));

      expect(model.weekSchedule!.entries.single.title, 'Math');
      expect(notices, 1);

      async.elapse(const Duration(seconds: 20));
      expect(provider.fetches, greaterThan(2));
      expect(notices, 1);

      provider.incomplete = false;
      async.elapse(const Duration(seconds: 31));
      final fetchesWhenComplete = provider.fetches;
      async.elapse(const Duration(minutes: 2));
      expect(provider.fetches, fetchesWhenComplete);
      model.dispose();
    });
  });
  test('widget maintenance on resume cannot strand a failing week', () {
    fakeAsync((async) {
      final provider = _NetworkScheduleProvider([_entry(weekStart, 'Math')]);
      final model = buildModel(provider);

      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(milliseconds: 200));
      model.setAppInForeground(false);
      provider.online = true;

      // The page resumes both the visible retry and the widget range refresh;
      // the latter supersedes the former through the shared update mutex.
      model.setAppInForeground(true);
      unawaited(model.refreshWidgetRangeInBackground());
      async.elapse(const Duration(seconds: 5));

      expect(model.visibleWeekLoadFailed, isFalse);
      expect(model.weekSchedule!.entries.single.title, 'Math');
      model.dispose();
    });
  });

  test('an empty week whose source answered 503 keeps the Retry notice', () {
    fakeAsync((async) {
      final provider = _NetworkScheduleProvider(const [])
        ..online = true
        ..incomplete = true;
      final model = buildModel(provider);

      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(milliseconds: 200));

      expect(model.visibleWeekLoadFailed, isTrue);
      model.dispose();
    });
  });

  test('a permanently incomplete week stops refetching after a few tries', () {
    fakeAsync((async) {
      final provider = _NetworkScheduleProvider([_entry(weekStart, 'Math')])
        ..online = true
        ..incomplete = true;
      final model = buildModel(provider);

      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(minutes: 2));
      final fetches = provider.fetches;
      expect(fetches, inInclusiveRange(5, 7));

      async.elapse(const Duration(minutes: 8));
      expect(provider.fetches, fetches);
      model.dispose();
    });
  });

  test('no retries while another section is shown', () {
    fakeAsync((async) {
      final provider = _NetworkScheduleProvider([_entry(weekStart, 'Math')]);
      final model = buildModel(provider);

      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(milliseconds: 200));
      model.setScheduleVisible(false);
      final fetches = provider.fetches;
      async.elapse(const Duration(minutes: 5));
      expect(provider.fetches, fetches);

      provider.online = true;
      model.setScheduleVisible(true);
      async.elapse(const Duration(milliseconds: 100));
      expect(model.weekSchedule!.entries.single.title, 'Math');
      model.dispose();
    });
  });

  test('paging away from a widget week still loads the new week', () {
    fakeAsync((async) {
      final nextWeek = DateTime(2027, 1, 11);
      final provider = _NetworkScheduleProvider([_entry(nextWeek, 'Lab')])
        ..online = true;
      final model = buildModel(provider);

      unawaited(model.openWeekContainingFromWidget(weekStart));
      async.elapse(const Duration(milliseconds: 100));
      unawaited(model.openWeekContaining(nextWeek));
      async.elapse(const Duration(milliseconds: 300));

      expect(model.currentDateStart, nextWeek);
      expect(model.weekSchedule!.entries.single.title, 'Lab');
      model.dispose();
    });
  });

  test('a week with classes keeps an incomplete warning until complete', () {
    fakeAsync((async) {
      final provider = _NetworkScheduleProvider([_entry(weekStart, 'Math')])
        ..online = true
        ..incomplete = true;
      final model = buildModel(provider);

      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(milliseconds: 200));
      expect(model.visibleWeekIncomplete, isTrue);
      expect(model.visibleWeekLoadFailed, isFalse);

      // Still warned long after the 15 s snackbar.
      async.elapse(const Duration(seconds: 20));
      expect(model.visibleWeekIncomplete, isTrue);

      provider.incomplete = false;
      async.elapse(const Duration(seconds: 31));
      expect(model.visibleWeekIncomplete, isFalse);
      model.dispose();
    });
  });

  test('an incomplete refresh during paging retains its visible classes', () {
    fakeAsync((async) {
      final provider = _NetworkScheduleProvider([_entry(weekStart, 'Math')])
        ..online = true
        ..incomplete = true;
      final model = buildModel(provider);
      unawaited(model.openWeekContaining(weekStart));
      async.flushMicrotasks();
      model.beginVisiblePaging();
      async.elapse(const Duration(milliseconds: 200));

      model.endVisiblePaging(weekStart, DateTime(2027, 1, 11));
      expect(model.weekSchedule!.entries.single.title, 'Math');
      expect(model.visibleWeekIncomplete, isTrue);
      expect(model.visibleWeekLoadFailed, isFalse);
      model.dispose();
    });
  });

  test('a cached week that fails to refresh recovers after reconnecting', () {
    fakeAsync((async) {
      final provider = _NetworkScheduleProvider([_entry(weekStart, 'Math')])
        ..online = true;
      final model = buildModel(provider);
      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(milliseconds: 200));
      expect(model.weekSchedule!.entries.single.title, 'Math');

      provider
        ..online = false
        ..remote.add(_entry(weekStart.add(const Duration(days: 1)), 'Lab'));
      unawaited(model.refreshVisibleWeek());
      async.elapse(const Duration(seconds: 1));
      expect(model.weekSchedule!.entries, hasLength(1));

      provider.online = true;
      async.elapse(const Duration(seconds: 31));
      expect(model.weekSchedule!.entries, hasLength(2));

      final fetches = provider.fetches;
      async.elapse(const Duration(minutes: 5));
      expect(provider.fetches, fetches);
      model.dispose();
    });
  });

  test('a manual retry that maintenance cancels is rearmed', () {
    fakeAsync((async) {
      final provider = _NetworkScheduleProvider([_entry(weekStart, 'Math')]);
      final model = buildModel(provider);
      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(milliseconds: 200));
      expect(model.visibleWeekLoadFailed, isTrue);

      provider.online = true;
      unawaited(model.retryVisibleWeek());
      unawaited(model.refreshWidgetRangeInBackground());
      async.elapse(const Duration(seconds: 5));

      expect(model.visibleWeekLoadFailed, isFalse);
      expect(model.weekSchedule!.entries.single.title, 'Math');
      model.dispose();
    });
  });
  test('a failed retry keeps the incomplete-week warning', () {
    fakeAsync((async) {
      final provider = _NetworkScheduleProvider([_entry(weekStart, 'Math')])
        ..online = true
        ..incomplete = true;
      final model = buildModel(provider);

      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(milliseconds: 200));
      expect(model.visibleWeekIncomplete, isTrue);

      provider.online = false;
      async.elapse(const Duration(seconds: 3));
      expect(model.visibleWeekIncomplete, isTrue);
      expect(model.visibleWeekLoadFailed, isFalse);
      model.dispose();
    });
  });
}

ScheduleEntry _entry(DateTime day, String title) => ScheduleEntry(
  start: DateTime(day.year, day.month, day.day, 9),
  end: DateTime(day.year, day.month, day.day, 10),
  title: title,
  details: '',
  professor: '',
  room: '',
  type: ScheduleEntryType.Class,
);

class _NetworkScheduleProvider implements ScheduleProvider {
  final List<ScheduleEntry> remote;
  bool online = false;
  bool incomplete = false;
  String? url;
  final requestedWeeks = <DateTime>[];
  int get fetches => requestedWeeks.length;
  int _inFlight = 0;
  int maxConcurrentFetches = 0;
  final Map<String, Schedule> _stored = {};
  Duration cacheDelay = Duration.zero;
  Duration remoteDelay = const Duration(milliseconds: 20);

  _NetworkScheduleProvider(this.remote);

  @override
  Future<Schedule> getCachedSchedule(DateTime start, DateTime end) async {
    if (cacheDelay > Duration.zero) await Future<void>.delayed(cacheDelay);
    return _stored['$start'] ?? Schedule();
  }

  @override
  Future<DateTime?> getLastQueryTimeForWindow(
    DateTime start,
    DateTime end,
  ) async => _stored.containsKey('$start') ? DateTime(2026, 12, 1, 10) : null;

  @override
  Future<ScheduleQueryResult> getUpdatedSchedule(
    DateTime start,
    DateTime end,
    CancellationToken cancellationToken, {
    ScheduleRefreshOrigin origin = ScheduleRefreshOrigin.userBrowsing,
  }) async {
    requestedWeeks.add(start);
    _inFlight++;
    if (_inFlight > maxConcurrentFetches) maxConcurrentFetches = _inFlight;
    try {
      await Future<void>.delayed(remoteDelay);
      if (!online) {
        throw ScheduleQueryFailedException(StateError('offline'));
      }
      final schedule = Schedule.fromList(
        remote
            .where((e) => e.start.isBefore(end) && e.end.isAfter(start))
            .toList(),
      );
      if (url != null) schedule.urls.add(url!);
      if (incomplete) {
        return ScheduleQueryResult(
          schedule,
          const [],
          incompleteSources: {'extra'},
        );
      }
      _stored['$start'] = schedule;
      return ScheduleQueryResult(schedule, const []);
    } finally {
      _inFlight--;
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected ScheduleProvider call: $invocation');
}

class _FakeScheduleSourceProvider implements ScheduleSourceProvider {
  final ScheduleSource _source = _FakeScheduleSource();

  @override
  ScheduleSource get currentScheduleSource => _source;

  @override
  bool didSetupCorrectly() => true;

  @override
  void addDidChangeScheduleSourceCallback(OnDidChangeScheduleSource callback) {}

  @override
  void removeDidChangeScheduleSourceCallback(
    OnDidChangeScheduleSource callback,
  ) {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected call: $invocation');
}

class _FakeScheduleSource implements ScheduleSource {
  @override
  bool canQuery() => true;

  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? cancellationToken,
  ]) async => ScheduleQueryResult(Schedule(), const []);
}
