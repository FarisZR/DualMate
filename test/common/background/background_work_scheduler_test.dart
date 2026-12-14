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

  test('a background run for an unknown task does nothing', () async {
    await expectLater(runRegisteredTask('RemovedTask'), completes);
  });
}

class _RecordingTask extends TaskCallback {
  _RecordingTask(this._name);

  final String _name;
  int runs = 0;

  @override
  Future<void> run() async => runs++;

  @override
  Future<void> schedule() async {}

  @override
  Future<void> cancel() async {}

  @override
  String getName() => _name;
}
