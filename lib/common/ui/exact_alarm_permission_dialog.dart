import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/util/platform_util.dart';
import 'package:dualmate/native/widget/widget_helper.dart';
import 'package:flutter/material.dart';

enum ExactAlarmPermissionChoice { later, allow }

/// Requests Android exact-alarm permission when it is missing.
class ExactAlarmPermissionDialog {
  final WidgetHelper _widgetHelper = WidgetHelper();

  Future<ExactAlarmPermissionChoice?> showIfNeeded(BuildContext context) async {
    if (!PlatformUtil.isAndroid()) return null;
    final canSchedule = await _widgetHelper.canScheduleExactAlarms();
    if (canSchedule || !context.mounted) return null;

    return showDialog<ExactAlarmPermissionChoice>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          buttonPadding: const EdgeInsets.all(0),
          actionsPadding: const EdgeInsets.all(0),
          contentPadding: const EdgeInsets.all(0),
          title: Text(L.of(context).exactAlarmPermissionTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(L.of(context).exactAlarmPermissionMessage),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 0),
                child: _buildButtonBar(context),
              ),
            ],
          ),
        );
      },
    );
  }

  OverflowBar _buildButtonBar(BuildContext context) {
    return OverflowBar(
      spacing: 8,
      overflowSpacing: 8,
      children: <Widget>[
        TextButton(
          child: Text(L.of(context).exactAlarmPermissionLater.toUpperCase()),
          onPressed: () =>
              Navigator.pop(context, ExactAlarmPermissionChoice.later),
        ),
        TextButton(
          child: Text(L.of(context).exactAlarmPermissionAllow.toUpperCase()),
          onPressed: () async {
            await _widgetHelper.requestExactAlarmPermission();
            if (context.mounted)
              Navigator.pop(context, ExactAlarmPermissionChoice.allow);
          },
        ),
      ],
    );
  }
}
