import 'package:dualmate/common/background/background_work_scheduler.dart';
import 'package:dualmate/common/background/task_callback.dart';
import 'package:dualmate/common/background/void_background_work_scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiwi/kiwi.dart';

void main() {
  setUp(KiwiContainer().clear);
  tearDown(KiwiContainer().clear);

  test('hosts without Android background work get the void scheduler', () {
    final scheduler = createWorkScheduler();

    expect(scheduler, isA<VoidBackgroundWorkScheduler>());
    expect(scheduler.isSchedulingAvailable(), isFalse);
  });

  test(
    'a background run executes the task registered under its name',
    () async {
      final update = _RecordingTask('BackgroundScheduleUpdate');
      final other = _RecordingTask('BackgroundCanteenUpdate');
      KiwiContainer()
        ..registerInstance<TaskCallback>(update, name: update.getName())
        ..registerInstance<TaskCallback>(other, name: other.getName());

      await runRegisteredTask('BackgroundScheduleUpdate');

      expect(update.runs, 1);
      expect(other.runs, 0);
    },
  );

  test(
    'native refresh reports a partial failure after attempting both tasks',
    () async {
      final first = _RecordingTask('schedule', success: false);
      final second = _RecordingTask('canteen');
      KiwiContainer()
        ..registerInstance<TaskCallback>(first, name: first.getName())
        ..registerInstance<TaskCallback>(second, name: second.getName());
      expect(await runRegisteredRefreshes(['schedule', 'canteen']), false);
      expect(first.runs, 1);
      expect(second.runs, 1);
      expect(await runRegisteredRefreshes(['canteen']), true);
    },
  );

  test('a background run for an unknown task does nothing', () async {
    await expectLater(runRegisteredTask('RemovedTask'), completes);
  });
}

class _RecordingTask extends RefreshTask {
  _RecordingTask(this._name, {this.success = true});
  final bool success;

  final String _name;
  int runs = 0;

  @override
  Future<bool> refresh() async {
    runs++;
    return success;
  }

  @override
  Future<void> schedule() async {}

  @override
  Future<void> cancel() async {}

  @override
  String getName() => _name;
}
