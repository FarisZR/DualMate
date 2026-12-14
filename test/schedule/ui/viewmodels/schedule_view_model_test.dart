import 'package:dualmate/common/appstart/performance_fixture_mode.dart';
import 'package:dualmate/schedule/ui/viewmodels/schedule_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../schedule_test_data.dart';

void main() {
  test('fixture mode: an empty configuration finishes setup', () {
    if (!isPerformanceFixtureMode) return;
    final model = ScheduleViewModel(FakeScheduleSourceProvider(valid: false));
    addTearDown(model.dispose);
    model.initialize();
    expect(model.isInitializingScheduleSource, isFalse);
    expect(model.didAttemptSetup, isTrue);
    expect(model.didSetupProperly, isFalse);
  });

  test('a completed source change marks an empty setup as finished', () {
    final model = ScheduleViewModel(FakeScheduleSourceProvider());
    addTearDown(model.dispose);

    model.onDidChangeScheduleSource(EmptyScheduleSource(), false);

    expect(model.didSetupProperly, isFalse);
    expect(model.didAttemptSetup, isTrue);
    expect(model.isInitializingScheduleSource, isFalse);
  });

  test(
    'initialize does not notify isInitializingScheduleSource when already true',
    () {
      // In fixture mode initialization completes immediately (Issue 8 fix),
      // so a notification fires for the state change from true→false.
      if (isPerformanceFixtureMode) {
        return;
      }

      final viewModel = ScheduleViewModel(FakeScheduleSourceProvider());
      var notifications = 0;
      viewModel.addListener((_) => notifications += 1, const [
        'isInitializingScheduleSource',
      ]);

      viewModel.initialize();

      expect(notifications, 0);
      viewModel.dispose();
    },
  );

  test(
    'fixture mode: initialization completes immediately when source is valid',
    () {
      // This test verifies the fixture-mode fix for Issue 8.
      // Run with --dart-define=PERF_TEST_OFFLINE_FIXTURES=true to exercise
      // the fixture code path.  When the const is true, _scheduleInitialSetup
      // must mark initialization complete without waiting for a Timer callback.
      if (!isPerformanceFixtureMode) {
        return;
      }

      final viewModel = ScheduleViewModel(FakeScheduleSourceProvider());
      viewModel.initialize();

      expect(
        viewModel.isInitializingScheduleSource,
        isFalse,
        reason:
            'Fixture mode must complete initialization immediately '
            'when the source is already valid.',
      );
      expect(viewModel.didAttemptSetup, isTrue);
      viewModel.dispose();
    },
  );
}
