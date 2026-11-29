import 'package:dualmate/schedule/business/schedule_source_identity.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/service/ical/ical_schedule_source.dart';
import 'package:dualmate/schedule/ui/widgets/enter_url_dialog.dart';
import 'package:flutter/widgets.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/ui/widgets/schedule_source_change_confirmation.dart';

class EnterIcalDialog extends EnterUrlDialog {
  final ScheduleSourceProvider _scheduleSource;
  String _previousSourceIdentity = ScheduleSourceIdentity.none;

  EnterIcalDialog(this._scheduleSource);

  @override
  Future<String> loadUrl() async =>
      _scheduleSource.configuredValue(ScheduleSourceType.Ical);

  @override
  Future saveUrl(String url) async {
    await _scheduleSource.setupForIcal(url);
    await ScheduleSourceChangeConfirmation.finishCommittedChange(
      sourceProvider: _scheduleSource,
      previousSourceIdentity: _previousSourceIdentity,
    );
  }

  @override
  Future<bool> confirmSave(BuildContext context, String url) {
    _previousSourceIdentity = _scheduleSource.currentSourceIdentity;
    return ScheduleSourceChangeConfirmation.confirmIfNeeded(
      context: context,
      sourceProvider: _scheduleSource,
      nextType: ScheduleSourceType.Ical,
      nextIdentityValue: url,
    );
  }

  @override
  bool isValidUrl(String url) {
    return IcalScheduleSource.isValidUrl(url);
  }

  @override
  String hint(BuildContext context) {
    return L.of(context).onboardingIcalUrlHint;
  }

  @override
  String message(BuildContext context) {
    return L.of(context).onboardingIcalPageDescription;
  }

  @override
  String title(BuildContext context) {
    return L.of(context).onboardingIcalPageTitle;
  }

  @override
  String invalidUrl(BuildContext context) {
    return L.of(context).onboardingRaplaUrlInvalid;
  }
}
