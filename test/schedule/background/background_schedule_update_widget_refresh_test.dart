import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/native/widget/widget_helper.dart';
import 'package:dualmate/schedule/background/background_schedule_update.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:flutter_test/flutter_test.dart';

import '../schedule_test_data.dart';
import '../../support/fake_work_scheduler_service.dart';

void main() {
  test('successful background update requests widget refresh', () async {
    final scheduleProvider = _FakeScheduleProvider();
    final scheduleSource = FakeScheduleSourceProvider(
      source: EmptyScheduleSource(),
    );
    final scheduler = FakeWorkSchedulerService();
    final widgetHelper = _FakeWidgetHelper();

    final update = BackgroundScheduleUpdate(
      scheduleProvider,
      scheduleSource,
      scheduler,
      widgetHelper,
    );

    await update.updateSchedule();

    expect(scheduleProvider.updatedCalls, 1);
    expect(
      scheduleProvider.origins,
      everyElement(ScheduleRefreshOrigin.backgroundPeriodic),
    );
    expect(widgetHelper.refreshCalls, 1);
  });

  test('widget refresh failure is non-fatal', () async {
    final scheduleProvider = _FakeScheduleProvider();
    final scheduleSource = FakeScheduleSourceProvider(
      source: EmptyScheduleSource(),
    );
    final scheduler = FakeWorkSchedulerService();
    final widgetHelper = _FakeWidgetHelper(throwOnRefresh: true);

    final update = BackgroundScheduleUpdate(
      scheduleProvider,
      scheduleSource,
      scheduler,
      widgetHelper,
    );

    await update.updateSchedule();

    expect(scheduleProvider.updatedCalls, 1);
    expect(
      scheduleProvider.origins,
      everyElement(ScheduleRefreshOrigin.backgroundPeriodic),
    );
    expect(widgetHelper.refreshCalls, 1);
  });

  test('invalid source skips update and widget refresh', () async {
    final scheduleProvider = _FakeScheduleProvider();
    final scheduleSource = FakeScheduleSourceProvider(
      source: EmptyScheduleSource(canQuery: false),
    );
    final scheduler = FakeWorkSchedulerService();
    final widgetHelper = _FakeWidgetHelper();

    final update = BackgroundScheduleUpdate(
      scheduleProvider,
      scheduleSource,
      scheduler,
      widgetHelper,
    );

    await update.updateSchedule();

    expect(scheduleProvider.updatedCalls, 0);
    expect(widgetHelper.refreshCalls, 0);
  });

  test('schedule update failure does not trigger widget refresh', () async {
    final scheduleProvider = _ThrowingScheduleProvider();
    final scheduleSource = FakeScheduleSourceProvider(
      source: EmptyScheduleSource(),
    );
    final scheduler = FakeWorkSchedulerService();
    final widgetHelper = _FakeWidgetHelper();

    final update = BackgroundScheduleUpdate(
      scheduleProvider,
      scheduleSource,
      scheduler,
      widgetHelper,
    );

    await expectLater(update.updateSchedule(), completes);
    expect(widgetHelper.refreshCalls, 0);
  });
}

class _FakeScheduleProvider implements ScheduleProvider {
  int updatedCalls = 0;
  final List<ScheduleRefreshOrigin> origins = <ScheduleRefreshOrigin>[];

  @override
  Future<ScheduleQueryResult> getUpdatedSchedule(
    DateTime start,
    DateTime end,
    CancellationToken cancellationToken, {
    ScheduleRefreshOrigin origin = ScheduleRefreshOrigin.userBrowsing,
  }) async {
    updatedCalls++;
    origins.add(origin);
    return ScheduleQueryResult(Schedule(), const []);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnsupportedError('Unexpected ScheduleProvider call: $invocation');
  }
}

class _ThrowingScheduleProvider implements ScheduleProvider {
  @override
  Future<ScheduleQueryResult> getUpdatedSchedule(
    DateTime start,
    DateTime end,
    CancellationToken cancellationToken, {
    ScheduleRefreshOrigin origin = ScheduleRefreshOrigin.userBrowsing,
  }) async {
    throw Exception('schedule update failed');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnsupportedError('Unexpected ScheduleProvider call: $invocation');
  }
}

class _FakeWidgetHelper implements WidgetHelper {
  int refreshCalls = 0;
  final bool throwOnRefresh;

  _FakeWidgetHelper({this.throwOnRefresh = false});

  @override
  Future<void> requestWidgetRefresh() async {
    refreshCalls++;
    if (throwOnRefresh) {
      throw Exception('Widget refresh failed');
    }
  }

  @override
  Future<bool> canScheduleExactAlarms() async => true;

  @override
  Future<void> requestExactAlarmPermission() async {}
}
