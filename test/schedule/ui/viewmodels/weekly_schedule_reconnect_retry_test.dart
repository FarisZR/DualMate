import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../weekly_schedule_fixture.dart';

void main() {
  final weekStart = DateTime(2027, 1, 4);

  test('an uncached week opened offline fills in after reconnecting', () {
    fakeAsync((async) {
      final provider = TestScheduleProvider([classEntry(weekStart, 'Math')]);
      final model = weeklyModel(provider);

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
      final provider = TestScheduleProvider(const []);
      final model = weeklyModel(provider);

      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(minutes: 3));

      expect(provider.fetches, inInclusiveRange(6, 10));
      expect(provider.maxConcurrentFetches, 1);
      model.dispose();
    });
  });

  for (final sectionHidden in [false, true]) {
    test('retries pause while hidden and resume (section: $sectionHidden)', () {
      fakeAsync((async) {
        final provider = TestScheduleProvider([classEntry(weekStart, 'Math')]);
        final model = weeklyModel(provider);
        final setVisible = sectionHidden
            ? model.setScheduleVisible
            : model.setAppInForeground;

        unawaited(model.openWeekContaining(weekStart));
        async.elapse(const Duration(milliseconds: 200));
        expect(model.visibleWeekLoadFailed, isTrue);

        setVisible(false);
        final fetches = provider.fetches;
        async.elapse(const Duration(minutes: 5));
        expect(provider.fetches, fetches);

        provider.online = true;
        setVisible(true);
        async.elapse(const Duration(milliseconds: 50));
        expect(provider.fetches, fetches + 1);
        expect(model.visibleWeekLoadFailed, isFalse);
        expect(model.weekSchedule!.entries.single.title, 'Math');
        model.dispose();
      });
    });
  }

  test('leaving the failed week clears the notice and stops retrying it', () {
    fakeAsync((async) {
      final provider = TestScheduleProvider(const []);
      final model = weeklyModel(provider);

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

  test('reopening a fully fetched fresh week does not fetch again', () {
    fakeAsync((clock) {
      final provider = TestScheduleProvider([classEntry(weekStart, 'Math')])
        ..online = true;
      final otherWeek = DateTime(2027, 1, 18);
      provider.seedCache(otherWeek, []);
      final model = weeklyModel(provider);
      unawaited(model.openWeekContaining(weekStart));
      clock.elapse(const Duration(milliseconds: 200));
      expect(model.weekSchedule!.entries.single.title, 'Math');

      unawaited(model.openWeekContaining(otherWeek));
      clock.flushMicrotasks();
      unawaited(model.openWeekContaining(weekStart));
      clock.elapse(const Duration(seconds: 3));
      expect(provider.requestedWeeks, [weekStart]);
      model.dispose();
    });
  });

  test('an incomplete result keeps its notice until a retry completes it', () {
    fakeAsync((async) {
      final provider = TestScheduleProvider([classEntry(weekStart, 'Math')])
        ..online = true
        ..incomplete = true;
      final model = weeklyModel(provider);
      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(milliseconds: 200));

      expect(model.weekSchedule!.entries.single.title, 'Math');
      expect(model.visibleWeekIncomplete, isTrue);
      expect(model.visibleWeekLoadFailed, isFalse);
      expect(model.visibleWeekMayMissClasses, isTrue);

      async.elapse(const Duration(seconds: 20));
      expect(provider.fetches, greaterThan(2));
      expect(model.visibleWeekIncomplete, isTrue);
      expect(model.visibleWeekMayMissClasses, isTrue);

      provider.incomplete = false;
      async.elapse(const Duration(seconds: 31));
      expect(model.visibleWeekIncomplete, isFalse);
      expect(model.visibleWeekMayMissClasses, isFalse);
      final fetchesWhenComplete = provider.fetches;
      async.elapse(const Duration(minutes: 2));
      expect(provider.fetches, fetchesWhenComplete);
      model.dispose();
    });
  });
  test('an empty week whose source answered 503 keeps the Retry notice', () {
    fakeAsync((async) {
      final provider = TestScheduleProvider(const [])
        ..online = true
        ..incomplete = true;
      final model = weeklyModel(provider);

      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(milliseconds: 200));

      expect(model.visibleWeekLoadFailed, isTrue);
      model.dispose();
    });
  });

  test('a permanently incomplete week stops refetching after a few tries', () {
    fakeAsync((async) {
      final provider = TestScheduleProvider([classEntry(weekStart, 'Math')])
        ..online = true
        ..incomplete = true;
      final model = weeklyModel(provider);

      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(minutes: 2));
      final fetches = provider.fetches;
      expect(fetches, 6);

      async.elapse(const Duration(minutes: 8));
      expect(provider.fetches, fetches);
      model.dispose();
    });
  });

  test('paging away from a widget week still loads the new week', () {
    fakeAsync((async) {
      final nextWeek = DateTime(2027, 1, 11);
      final provider = TestScheduleProvider([classEntry(nextWeek, 'Lab')])
        ..online = true;
      final model = weeklyModel(provider);

      unawaited(model.openWeekContainingFromWidget(weekStart));
      async.elapse(const Duration(milliseconds: 100));
      unawaited(model.openWeekContaining(nextWeek));
      async.elapse(const Duration(milliseconds: 300));

      expect(model.currentDateStart, nextWeek);
      expect(model.weekSchedule!.entries.single.title, 'Lab');
      model.dispose();
    });
  });

  test('a cached week that fails to refresh recovers after reconnecting', () {
    fakeAsync((async) {
      final provider = TestScheduleProvider([classEntry(weekStart, 'Math')])
        ..online = true;
      final model = weeklyModel(provider);
      unawaited(model.openWeekContaining(weekStart));
      async.elapse(const Duration(milliseconds: 200));
      expect(model.weekSchedule!.entries.single.title, 'Math');

      provider
        ..online = false
        ..remote.add(classEntry(weekStart.add(const Duration(days: 1)), 'Lab'));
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

  test('a failed retry keeps the incomplete-week warning', () {
    fakeAsync((async) {
      final provider = TestScheduleProvider([classEntry(weekStart, 'Math')])
        ..online = true
        ..incomplete = true;
      final model = weeklyModel(provider);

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
