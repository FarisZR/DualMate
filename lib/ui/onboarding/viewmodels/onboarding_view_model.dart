import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/logging/analytics.dart';
import 'package:dualmate/common/ui/viewmodels/base_view_model.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/ui/onboarding/viewmodels/select_source_view_model.dart';
import 'package:dualmate/ui/onboarding/onboardin_step.dart';

typedef OnboardingFinished = void Function();

class OnboardingViewModel extends BaseViewModel {
  final PreferencesProvider preferencesProvider;
  final ScheduleSourceProvider scheduleSourceProvider;
  final OnboardingFinished _onboardingFinished;

  final List<String> steps = [
    "selectSource",
    "rapla",
    "ical",
    "dualis",
    "canteenLocation",
  ];

  final Map<String, OnboardingStep> pages = {
    "selectSource": SelectSourceOnboardingStep(),
    "rapla": RaplaOnboardingStep(),
    "ical": IcalOnboardingStep(),
    "dualis": DualisCredentialsOnboardingStep(),
    "canteenLocation": SelectCanteenLocationOnboardingStep(),
  };

  final Map<String, int> stepsBackstack = {};

  int _stepIndex = 0;
  int get stepIndex => _stepIndex;

  String get currentStep => steps[_stepIndex];

  bool get currentPageValid => pages[currentStep]?.viewModel().isValid ?? false;
  bool get isLastStep => _stepIndex >= steps.length - 1;

  get onboardingSteps => steps.length;

  bool _didStepForward = true;
  bool get didStepForward => _didStepForward;

  OnboardingViewModel(
    this.preferencesProvider,
    this.scheduleSourceProvider,
    this._onboardingFinished,
  ) {
    for (var page in pages.values) {
      page.viewModel().addListener(() {
        notifyListeners("currentPageValid");
      }, ["isValid"]);
    }

    analytics.logTutorialBegin();
    analytics.setUserProperty(name: "onboarding_finished", value: "false");
  }

  void previousPage() {
    if (stepsBackstack.length == 0) {
      return;
    }

    var lastPage = stepsBackstack.keys.last;

    _stepIndex = stepsBackstack[lastPage] ?? _stepIndex;

    stepsBackstack.remove(lastPage);

    _didStepForward = false;

    notifyListeners();
  }

  Future<void> nextPage() async {
    if (!currentPageValid &&
        !(pages[currentStep]?.viewModel().canSkip ?? true)) {
      return;
    }

    if (_stepIndex == steps.length - 1) {
      stepsBackstack[currentStep] = _stepIndex;
      await finishOnboarding();
      return;
    }

    var nextDesiredStep = pages[currentStep]?.nextStep() ?? currentStep;

    stepsBackstack[currentStep] = _stepIndex;

    while (nextDesiredStep != currentStep) {
      _stepIndex++;
    }

    _didStepForward = true;

    notifyListeners();
  }

  Future<void> finishOnboarding() async {
    for (var step in stepsBackstack.keys) {
      var page = pages[step];
      if (page != null) {
        await page.viewModel().save();
      }
    }

    // The Dualis step stores its credentials after the Rapla and iCal steps
    // saved their timetable, and a supplemental Dualis timetable needs them.
    final selection =
        pages['selectSource']!.viewModel() as SelectSourceViewModel;
    switch (selection.scheduleSourceType) {
      case ScheduleSourceType.Dualis:
        await scheduleSourceProvider.setupForDualis();
      case ScheduleSourceType.None:
        await scheduleSourceProvider.setupWithoutSchedule();
      case ScheduleSourceType.Rapla || ScheduleSourceType.Ical:
        await scheduleSourceProvider.setupScheduleSource();
    }

    _onboardingFinished.call();

    await analytics.logTutorialComplete();
    await analytics.setUserProperty(name: "onboarding_finished", value: "true");
  }
}
