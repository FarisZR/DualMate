import 'package:dualmate/canteen/business/canteen_provider.dart';
import 'package:dualmate/common/background/task_callback.dart';
import 'package:dualmate/common/background/work_scheduler_service.dart';
import 'package:dualmate/common/logging/app_diagnostics.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/date_utils.dart';

class BackgroundCanteenUpdate extends RefreshTask {
  static const String name = 'BackgroundCanteenUpdate';
  final CanteenProvider _canteenProvider;
  final WorkSchedulerService _scheduler;
  static const Duration _retryInterval = Duration(hours: 8);

  BackgroundCanteenUpdate(this._canteenProvider, this._scheduler);

  @override
  Future<bool> refresh() async {
    var today = toStartOfDay(DateTime.now());
    var token = CancellationToken();

    try {
      for (final week in [today, addDays(today, 7)]) {
        await _canteenProvider.refreshWeekIfStale(
          week,
          staleAfter: Duration.zero,
          cancellationToken: token,
          prefetchNextWeek: false,
        );
      }
    } catch (exception, trace) {
      print("Background canteen update failed");
      print(exception);
      print(trace);
      try {
        await AppDiagnostics.instance.reportCaughtException(
          exception,
          trace,
          message: 'Background canteen update failed',
          tags: {'feature': 'canteen'},
          contexts: {
            'canteen_update': {'task': name},
          },
        );
      } catch (reportError, reportTrace) {
        print("Failed to report exception:");
        print(reportError);
        print(reportTrace);
      }
      print("Background canteen update status: failure");
      print(
        "Background canteen update next: retry in ${_retryInterval.inHours}h",
      );
      return false;
    }

    print("Finished updating canteen data");
    print("Background canteen update status: success");
    return true;
  }

  @override
  Future<void> cancel() async {
    await _scheduler.cancelTask(getName());
  }

  @override
  Future<void> schedule() async {
    await _scheduler.schedulePeriodic(_retryInterval, getName(), true);
  }

  @override
  String getName() {
    return name;
  }
}
