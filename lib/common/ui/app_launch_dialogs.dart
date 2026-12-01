import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/logging/crash_reporting.dart';
import 'package:dualmate/common/ui/exact_alarm_permission_dialog.dart';
import 'package:dualmate/common/ui/rate_in_store_dialog.dart';
import 'package:dualmate/common/ui/widget_help_dialog.dart';
import 'package:flutter/material.dart';

bool shouldShowExactAlarmDialog({
  required int appLaunchCounter,
  required DateTime? deferredUntil,
  required DateTime now,
}) =>
    appLaunchCounter >= 1 &&
    (deferredUntil == null || !now.isBefore(deferredUntil));

///
/// Helper class which manages the dialogs which are shown when the app is
/// launched
///
class AppLaunchDialog {
  static const _exactAlarmDeferral = Duration(days: 30);
  final PreferencesProvider _preferencesProvider;

  AppLaunchDialog(this._preferencesProvider);

  Future<void> showAppLaunchDialogs(BuildContext context) async {
    final appLaunchCounter = await _preferencesProvider.getAppLaunchCounter();

    await _preferencesProvider.setAppLaunchCounter(appLaunchCounter + 1);

    await RateInStoreDialog(
      _preferencesProvider,
      appLaunchCounter,
    ).showIfNeeded(context);

    await WidgetHelpDialog(
      _preferencesProvider,
      appLaunchCounter,
    ).showIfNeeded(context);

    final deferredUntil = await _preferencesProvider
        .getExactAlarmPromptDeferredUntil();
    if (!context.mounted) return;
    if (shouldShowExactAlarmDialog(
      appLaunchCounter: appLaunchCounter,
      deferredUntil: deferredUntil,
      now: DateTime.now(),
    )) {
      final choice = await ExactAlarmPermissionDialog().showIfNeeded(context);
      if (choice == ExactAlarmPermissionChoice.later) {
        try {
          await _preferencesProvider.setExactAlarmPromptDeferredUntil(
            DateTime.now().add(_exactAlarmDeferral),
          );
        } catch (error, trace) {
          await reportException(error, trace);
        }
      }
    }
  }
}
