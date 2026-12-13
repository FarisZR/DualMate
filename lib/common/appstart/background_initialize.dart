import 'package:dualmate/canteen/background/background_canteen_update.dart';
import 'package:dualmate/common/background/task_callback.dart';
import 'package:dualmate/common/background/work_scheduler_service.dart';
import 'package:dualmate/schedule/background/background_schedule_update.dart';
import 'package:dualmate/schedule/ui/notification/next_day_information_notification.dart';
import 'package:dualmate/schedule/reminders/class_reminder_controller.dart';
import 'package:kiwi/kiwi.dart';
import 'package:dualmate/schedule/business/schedule_filter.dart';
import 'package:dualmate/schedule/data/timetable_repository.dart';

class BackgroundInitialize {
  final WorkSchedulerService Function() _createScheduler;

  BackgroundInitialize(this._createScheduler);

  Future<void> setupBackgroundScheduling() async {
    final scheduler = _createScheduler();
    final container = KiwiContainer();
    container.registerInstance<WorkSchedulerService>(scheduler);
    final reminderController = container.isRegistered<ClassReminderController>()
        ? container.resolve<ClassReminderController>()
        : null;

    final tasks = <TaskCallback>[
      BackgroundCanteenUpdate(container.resolve(), container.resolve()),
      BackgroundScheduleUpdate(
        container.resolve(),
        container.resolve(),
        container.resolve(),
        container.resolve(),
        reminderController: reminderController,
      ),
      NextDayInformationNotification(
        container.resolve(),
        container.resolve(),
        container.resolve(),
        container.resolve(),
        ScheduleFilter(container.resolve<TimetableRepository>()),
      ),
    ];

    for (final task in tasks) {
      container.registerInstance(task, name: task.getName());
    }

    for (var task in tasks) {
      await task.schedule();
    }
  }
}
