import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/ui/onboarding/viewmodels/onboarding_view_model_base.dart';

class SelectSourceViewModel extends OnboardingStepViewModel {
  ScheduleSourceType _scheduleSourceType = ScheduleSourceType.Rapla;
  ScheduleSourceType get scheduleSourceType => _scheduleSourceType;

  SelectSourceViewModel() {
    setIsValid(true);
  }

  void setScheduleSourceType(ScheduleSourceType type) {
    _scheduleSourceType = type;
    setIsValid(true);

    notifyListeners("scheduleSourceType");
  }

  @override
  Future<void> save() async {}

  String nextStep() {
    switch (_scheduleSourceType) {
      case ScheduleSourceType.Rapla:
        return "rapla";
      case ScheduleSourceType.Dualis:
        return "dualis";
      case ScheduleSourceType.None:
        return "dualis";
      case ScheduleSourceType.Ical:
        return "ical";
    }
  }
}
