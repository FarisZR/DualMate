import 'package:dualmate/common/background/work_scheduler_service.dart';

class VoidBackgroundWorkScheduler extends WorkSchedulerService {
  VoidBackgroundWorkScheduler() {
    print("Background scheduling is not available!");
  }

  @override
  Future<void> scheduleOneShotTaskAt(
    DateTime date,
    String id,
    String name,
  ) async {
    final delay = date.difference(DateTime.now());
    print(
      "Did not schedule one shot task: $id. With a delay of ${delay.inMinutes} minutes.",
    );
  }

  @override
  Future<void> cancelTask(String id) async {
    print("Cancelled task $id");
  }

  @override
  Future<void> schedulePeriodic(
    Duration delay,
    String id, [
    bool needsNetwork = false,
  ]) async {
    print(
      "Did not schedule periodic task: $id. With a delay of ${delay.inMinutes} minutes. Requires network: $needsNetwork",
    );
  }

  @override
  bool isSchedulingAvailable() {
    return false;
  }
}
