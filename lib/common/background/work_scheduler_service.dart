abstract class WorkSchedulerService {
  /// Scheduling another task under the same [id] replaces it; [name] selects
  /// the registered task that runs.
  Future<void> scheduleOneShotTaskAt(DateTime date, String id, String name);

  Future<void> cancelTask(String id);

  Future<void> schedulePeriodic(
    Duration delay,
    String id, [
    bool needsNetwork = false,
  ]);

  bool isSchedulingAvailable();
}
