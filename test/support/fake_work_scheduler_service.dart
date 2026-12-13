import 'package:dualmate/common/background/work_scheduler_service.dart';

/// In-memory [WorkSchedulerService] test double with configurable availability
/// and call recording.
class FakeWorkSchedulerService implements WorkSchedulerService {
  final bool available;
  final List<DateTime> scheduledAt = <DateTime>[];
  final List<String> cancelledIds = <String>[];

  FakeWorkSchedulerService({this.available = true});

  @override
  bool isSchedulingAvailable() => available;

  @override
  Future<void> cancelTask(String id) async {
    cancelledIds.add(id);
  }

  @override
  Future<void> scheduleOneShotTaskAt(
    DateTime date,
    String id,
    String name,
  ) async {
    scheduledAt.add(date);
  }

  @override
  Future<void> schedulePeriodic(
    Duration delay,
    String id, [
    bool needsNetwork = false,
  ]) async {}
}
