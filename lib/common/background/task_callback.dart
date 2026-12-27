abstract class TaskCallback {
  Future<void> run();

  Future<void> schedule();

  Future<void> cancel();

  String getName();
}

/// Hosts such as BGTaskScheduler need the outcome of the refresh.
abstract class RefreshTask extends TaskCallback {
  Future<bool> refresh();

  @override
  Future<void> run() async {
    await refresh();
  }
}
