import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/background/calendar_synchronizer.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../schedule_test_data.dart';

void main() {
  for (final (enabled, expectedOrigins) in [
    (false, const <ScheduleRefreshOrigin>[]),
    (true, const [ScheduleRefreshOrigin.foregroundMaintenance]),
  ]) {
    test('delayed calendar sync with local calendar enabled=$enabled '
        'requests $expectedOrigins', () {
      fakeAsync((async) {
        final scheduleProvider = _TrackingScheduleProvider();
        final synchronizer = CalendarSynchronizer(
          scheduleProvider,
          FakeScheduleSourceProvider(),
          _FakePreferencesProvider(),
          localCalendarEnabled: enabled,
        );

        synchronizer.scheduleSyncInAFewSeconds();
        async.elapse(const Duration(seconds: 10));
        async.flushMicrotasks();

        expect(scheduleProvider.origins, expectedOrigins);
      });
    });
  }
}

class _TrackingScheduleProvider implements ScheduleProvider {
  final List<ScheduleRefreshOrigin> origins = <ScheduleRefreshOrigin>[];

  @override
  Future<ScheduleQueryResult> getUpdatedSchedule(
    DateTime start,
    DateTime end,
    CancellationToken cancellationToken, {
    ScheduleRefreshOrigin origin = ScheduleRefreshOrigin.userBrowsing,
  }) async {
    origins.add(origin);
    return ScheduleQueryResult(Schedule(), const []);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnsupportedError('Unexpected ScheduleProvider call: $invocation');
  }
}

class _FakePreferencesProvider implements PreferencesProvider {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnsupportedError('Unexpected PreferencesProvider call: $invocation');
  }
}
