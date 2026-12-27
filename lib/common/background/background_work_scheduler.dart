import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:dualmate/common/appstart/app_initializer.dart';
import 'package:dualmate/common/appstart/performance_fixture_mode.dart';
import 'package:dualmate/common/logging/app_diagnostics.dart';
import 'package:dualmate/common/logging/sentry_configuration.dart';
import 'package:dualmate/common/background/task_callback.dart';
import 'package:dualmate/common/background/void_background_work_scheduler.dart';
import 'package:dualmate/common/background/work_scheduler_service.dart';
import 'package:flutter/widgets.dart';
import 'package:kiwi/kiwi.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:workmanager/workmanager.dart';

/// Reliable background scheduling only works on Android.
WorkSchedulerService createWorkScheduler() =>
    Platform.isAndroid && !isPerformanceFixtureMode
    ? BackgroundWorkScheduler()
    : VoidBackgroundWorkScheduler();

Future<void> runRegisteredTask(String name) async {
  final container = KiwiContainer();
  if (!container.isRegistered<TaskCallback>(name: name)) return;
  await container.resolve<TaskCallback>(name).run();
}

Future<bool> runRegisteredRefreshes(List<String> names) async {
  final container = KiwiContainer();
  final outcomes = await Future.wait(
    names.map((name) async {
      if (!container.isRegistered<TaskCallback>(name: name)) return false;
      final task = container.resolve<TaskCallback>(name);
      if (task is! RefreshTask) return false;
      return task.refresh();
    }),
  );
  return outcomes.every((success) => success);
}

/// Runs registered tasks through Android WorkManager, even while the app is
/// closed. Scheduling a task again under the same id replaces the old one.
class BackgroundWorkScheduler extends WorkSchedulerService {
  static Future<void>? _sentryInitFuture;

  final Workmanager workmanager = Workmanager();

  BackgroundWorkScheduler() {
    print("Initialize background scheduling");
    unawaited(workmanager.initialize(callbackDispatcher));
  }

  @override
  Future<void> scheduleOneShotTaskAt(
    DateTime date,
    String id,
    String name,
  ) async {
    final delay = date.difference(DateTime.now());
    print(
      "Scheduling one shot task: $id. With a delay of ${delay.inMinutes} minutes.",
    );

    await workmanager.registerOneOffTask(
      id,
      name,
      existingWorkPolicy: ExistingWorkPolicy.replace,
      initialDelay: delay,
    );
  }

  @override
  Future<void> cancelTask(String id) async {
    await workmanager.cancelByUniqueName(id);
    print("Cancelled task $id");
  }

  /// The first run happens after [delay]; [id] also names the callback.
  @override
  Future<void> schedulePeriodic(
    Duration delay,
    String id, [
    bool needsNetwork = false,
  ]) async {
    print(
      "Scheduling periodic task: $id. With a delay of ${delay.inMinutes} minutes. Requires network: $needsNetwork",
    );

    await workmanager.registerPeriodicTask(
      id,
      id,
      frequency: delay,
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      initialDelay: delay,
      constraints: Constraints(
        networkType: needsNetwork
            ? NetworkType.connected
            : NetworkType.notRequired,
      ),
    );
  }

  @pragma('vm:entry-point')
  static Future<bool> backgroundTaskMain(taskId, inputData) async {
    try {
      print("Background task started: $taskId with data: $inputData");

      await _ensureSentryInitialized();

      await initializeAppBackground(
        true,
        createWorkScheduler: createWorkScheduler,
      );

      await runRegisteredTask(taskId);
    } catch (e, trace) {
      print("Background task failed:");
      print(e);
      print(trace);
      try {
        await AppDiagnostics.instance.reportCaughtException(
          e,
          trace,
          message: 'Background task failed',
          tags: {'feature': 'background'},
          contexts: {
            'background_task': {
              'taskId': '$taskId',
              'hasInputData': inputData != null,
            },
          },
        );
      } catch (reportError, reportTrace) {
        print("Failed to report exception:");
        print(reportError);
        print(reportTrace);
      }
      return false;
    }

    print("Background task finished successfully");

    return true;
  }

  static Future<void> _ensureSentryInitialized() async {
    if (!isSentryRuntimeEnabled() || Sentry.isEnabled) {
      return;
    }

    final existingInit = _sentryInitFuture;
    if (existingInit != null) {
      await existingInit;
      return;
    }

    final initFuture = SentryFlutter.init(configureSentryOptions);
    _sentryInitFuture = initFuture;

    try {
      await initFuture;
    } catch (_) {
      if (identical(_sentryInitFuture, initFuture)) {
        _sentryInitFuture = null;
      }
      rethrow;
    }
  }

  @override
  bool isSchedulingAvailable() {
    return true;
  }
}

/// WorkManager stores a handle to this function, so its name and library must
/// stay stable for tasks scheduled by an earlier app version.
@pragma('vm:entry-point')
void callbackDispatcher() {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  Workmanager().executeTask(BackgroundWorkScheduler.backgroundTaskMain);
}
