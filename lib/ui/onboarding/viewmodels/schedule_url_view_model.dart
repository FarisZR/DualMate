import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/service/ical/ical_schedule_source.dart';
import 'package:dualmate/schedule/service/rapla/rapla_schedule_source.dart';
import 'package:dualmate/ui/onboarding/viewmodels/onboarding_view_model_base.dart';
import 'package:flutter/services.dart';

/// The Rapla or iCal link step of onboarding.
class ScheduleUrlViewModel extends OnboardingStepViewModel {
  final ScheduleSourceType type;
  final bool Function(String url) _isValidUrl;
  final Future<void> Function(String url) _save;

  ScheduleUrlViewModel.rapla(ScheduleSourceProvider sources)
    : type = ScheduleSourceType.Rapla,
      _isValidUrl = RaplaScheduleSource.isValidUrl,
      _save = sources.setupForRapla;

  // Keep what the student typed so the text field never jumps; validation
  // accepts surrounding spaces and saving stores the trimmed link.
  ScheduleUrlViewModel.ical(ScheduleSourceProvider sources)
    : type = ScheduleSourceType.Ical,
      _isValidUrl = IcalScheduleSource.isValidUrl,
      _save = ((url) => sources.setupForIcal(url.trim()));

  String _url = "";
  String get url => _url;

  bool urlHasError = false;

  void setUrl(String url) {
    _url = url;
    notifyListeners("url");

    urlHasError = !_isValidUrl(_url);
    setIsValid(!urlHasError);
    notifyListeners("urlHasError");
  }

  Future<void> pasteUrl() async {
    final data = await Clipboard.getData('text/plain');
    final text = data?.text;
    if (text != null) setUrl(text);
  }

  @override
  Future<void> save() => _save(_url);
}
