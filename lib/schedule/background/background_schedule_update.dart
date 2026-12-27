import 'package:dualmate/common/background/task_callback.dart';
import 'package:dualmate/common/background/work_scheduler_service.dart';
import 'package:dualmate/common/logging/app_diagnostics.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/native/widget/widget_helper.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:dualmate/schedule/reminders/class_reminder_controller.dart';
import 'package:kiwi/kiwi.dart';

class BackgroundScheduleUpdate extends RefreshTask {
  static const String name = 'BackgroundScheduleUpdate';
  static const Duration _updateInterval = Duration(hours: 4);
  final ScheduleProvider scheduleProvider;
  final ScheduleSourceProvider scheduleSource;
  final WorkSchedulerService scheduler;
  final WidgetHelper widgetHelper;
  final ClassReminderController? reminderController;

  BackgroundScheduleUpdate(
    this.scheduleProvider,
    this.scheduleSource,
    this.scheduler,
    this.widgetHelper, {
    this.reminderController,
  });

  @override
  Future<bool> refresh() async {
    if (!scheduleSource.currentScheduleSource.canQuery()) {
      print("Cancelled update due to an invalid schedule source configuration");
      return true;
    }

    var today = toStartOfWeek(DateTime.now());
    var end = addDays(today, 14);

    var cancellationToken = CancellationToken();

    final bool complete;
    try {
      final result = await scheduleProvider.getUpdatedSchedule(
        today,
        end,
        cancellationToken,
        origin: ScheduleRefreshOrigin.backgroundPeriodic,
      );
      complete = !result.affectsRequestedSchedule;
      final controller =
          reminderController ??
          (KiwiContainer().isRegistered<ClassReminderController>()
              ? KiwiContainer().resolve<ClassReminderController>()
              : null);
      await controller?.queue.drain();
    } catch (e, trace) {
      final queryFailed = e is ScheduleQueryFailedException;
      final failure = queryFailed
          ? 'Background schedule update failed'
          : 'Background schedule update unexpected failure';
      print(failure);
      print(e is ScheduleQueryFailedException ? e.innerException : e);
      print(trace);
      await AppDiagnostics.instance.reportCaughtException(
        e,
        trace,
        message: failure,
        tags: {'feature': 'schedule'},
        contexts: {
          'schedule_update': {
            'origin': ScheduleRefreshOrigin.backgroundPeriodic.name,
            'kind': queryFailed ? 'query_failed' : 'unexpected',
          },
        },
      );
      print("Background schedule update status: failure");
      print(
        "Background schedule update next: retry in ${_updateInterval.inHours}h",
      );
      return false;
    }

    try {
      await widgetHelper.requestWidgetRefresh();
    } catch (e, trace) {
      print("Background schedule widget refresh failed");
      print(e);
      print(trace);
      await AppDiagnostics.instance.reportCaughtException(
        e,
        trace,
        message: 'Background schedule widget refresh failed',
        tags: {'feature': 'widgets'},
        contexts: {
          'widget_refresh': {'task': name},
        },
      );
    }

    print("Finished updating schedule");
    print(
      "Background schedule update status: ${complete ? 'success' : 'partial'}",
    );
    return complete;
  }

  @override
  Future<void> cancel() async {
    await scheduler.cancelTask(getName());
  }

  @override
  Future<void> schedule() async {
    await scheduler.schedulePeriodic(_updateInterval, getName(), true);
  }

  @override
  String getName() {
    return name;
  }
}
