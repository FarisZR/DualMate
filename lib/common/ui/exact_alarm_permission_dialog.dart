import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/util/platform_util.dart';
import 'package:dualmate/native/widget/widget_helper.dart';
import 'package:flutter/material.dart';

/// Requests Android exact-alarm permission when it is missing.
class ExactAlarmPermissionDialog {
  final WidgetHelper _widgetHelper = WidgetHelper();

  Future<bool> showAndCheckDeferral(BuildContext context) async {
    if (!PlatformUtil.isAndroid()) return false;
    final canSchedule = await _widgetHelper.canScheduleExactAlarms();
    if (canSchedule || !context.mounted) return false;

    final deferred = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          icon: const Icon(Icons.alarm_on_rounded),
          title: Text(L.of(context).exactAlarmPermissionTitle),
          content: Text(L.of(context).exactAlarmPermissionMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(L.of(context).exactAlarmPermissionLater),
            ),
            FilledButton(
              onPressed: () async {
                await _widgetHelper.requestExactAlarmPermission();
                if (context.mounted) Navigator.pop(context);
              },
              child: Text(L.of(context).exactAlarmPermissionAllow),
            ),
          ],
        );
      },
    );
    return deferred ?? false;
  }
}
