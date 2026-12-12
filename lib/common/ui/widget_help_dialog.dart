import 'package:dualmate/common/application_constants.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/util/platform_util.dart';
import 'package:flutter/material.dart';

///
/// Dialog which informs the user, that there is a widget for the home screen
///
class WidgetHelpDialog {
  final PreferencesProvider _preferencesProvider;
  final int _appLaunchCounter;

  WidgetHelpDialog(this._preferencesProvider, this._appLaunchCounter);

  Future<void> showIfNeeded(BuildContext context) async {
    if (!PlatformUtil.isAndroid()) return;
    if (await _preferencesProvider.getDidShowWidgetHelpDialog()) return;

    if (_appLaunchCounter >= WidgetHelpLaunchAfter) {
      await _preferencesProvider.setDidShowWidgetHelpDialog(true);
      await _showDialog(context);
    }
  }

  Future<void> _showDialog(BuildContext context) async {
    return await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          scrollable: true,
          icon: const Icon(Icons.widgets_outlined),
          title: Text(L.of(context).widgetHelpDialogTitle),
          content: Text(L.of(context).widgetHelpDialogMessage),
          actions: [
            FilledButton.tonal(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(MaterialLocalizations.of(context).okButtonLabel),
            ),
          ],
        );
      },
    );
  }
}
