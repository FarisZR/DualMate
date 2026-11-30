import 'dart:async';

import 'package:dualmate/canteen/business/canteen_location_service.dart';
import 'package:dualmate/canteen/business/canteen_provider.dart';
import 'package:dualmate/canteen/model/daily_menu.dart';
import 'package:dualmate/native/widget/widget_helper.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/model/schedule.dart';

class WidgetUpdateCallback {
  final WidgetHelper _widgetHelper;

  WidgetUpdateCallback(this._widgetHelper);

  void registerScheduleCallback(ScheduleProvider provider) {
    provider.addScheduleUpdatedCallback(_scheduleCallback);
  }

  void registerCanteenCallback(
    CanteenProvider provider,
    CanteenLocationService locations,
  ) {
    provider.addMenuUpdatedCallback(_canteenCallback);
    locations.selectedLocationChanges.listen((_) {
      unawaited(_widgetHelper.requestWidgetRefresh());
    });
  }

  Future<void> _scheduleCallback(
    Schedule schedule,
    DateTime start,
    DateTime end,
  ) async {
    await _widgetHelper.requestWidgetRefresh();
  }

  Future<void> _canteenCallback(
    List<DailyMenu> menus,
    DateTime start,
    DateTime end,
  ) async {
    await _widgetHelper.requestWidgetRefresh();
  }
}
