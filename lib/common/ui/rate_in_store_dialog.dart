import 'package:dualmate/common/application_constants.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/logging/analytics.dart';
import 'package:dualmate/common/util/platform_util.dart';
import 'package:flutter/material.dart';
import 'package:in_app_review/in_app_review.dart';

///
/// Dialog which asks the user to rate the app in the store
///
class RateInStoreDialog {
  final PreferencesProvider _preferencesProvider;
  final int _appLaunchCounter;

  RateInStoreDialog(this._preferencesProvider, this._appLaunchCounter);

  Future<void> showIfNeeded(BuildContext context) async {
    if (!PlatformUtil.isAndroid()) return;
    if (await _preferencesProvider.getDontShowRateNowDialog()) return;

    if (_appLaunchCounter >=
        await _preferencesProvider.getNextRateInStoreLaunchCount()) {
      await _showRateDialog(context);
    }
  }

  Future<void> _showRateDialog(BuildContext context) async {
    await analytics.logEvent(name: "rateRequestShown");

    return await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          icon: const Icon(Icons.star_outline_rounded),
          title: Text(L.of(context).rateDialogTitle),
          content: Text(L.of(context).rateDialogMessage),
          actions: [
            TextButton(
              onPressed: () {
                _rateNever();
                Navigator.of(context).pop();
              },
              child: Text(L.of(context).rateDialogDoNotRateButton),
            ),
            TextButton(
              onPressed: () {
                _rateLater();
                Navigator.of(context).pop();
              },
              child: Text(L.of(context).rateDialogRateLaterButton),
            ),
            FilledButton(
              onPressed: () {
                _rateNow();
                Navigator.of(context).pop();
              },
              child: Text(L.of(context).rateDialogRateNowButton),
            ),
          ],
        );
      },
    );
  }

  Future<void> _rateLater() async {
    await analytics.logEvent(name: "rateLater");

    await _preferencesProvider.setNextRateInStoreLaunchCount(
        RateInStoreLaunchAfter + _appLaunchCounter);
  }

  Future<void> _rateNow() async {
    final inAppReview = InAppReview.instance;
    if (await inAppReview.isAvailable()) {
      await inAppReview.openStoreListing();
    }
    await analytics.logEvent(name: "rateNow");
    await _preferencesProvider.setDontShowRateNowDialog(true);
  }

  Future<void> _rateNever() async {
    await analytics.logEvent(name: "rateNever");
    await _preferencesProvider.setDontShowRateNowDialog(true);
  }
}
