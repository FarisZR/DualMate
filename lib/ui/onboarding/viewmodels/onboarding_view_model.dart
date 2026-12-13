import 'package:dualmate/common/logging/analytics.dart';
import 'package:dualmate/common/ui/viewmodels/base_view_model.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/ui/onboarding/viewmodels/schedule_url_view_model.dart';
import 'package:dualmate/ui/onboarding/viewmodels/select_source_view_model.dart';
import 'package:dualmate/ui/onboarding/onboardin_step.dart';

typedef OnboardingFinished = void Function();

class OnboardingViewModel extends BaseViewModel {
  final ScheduleSourceProvider scheduleSourceProvider;
  final OnboardingFinished _onboardingFinished;

  late final Map<String, OnboardingStep> pages = {
    "selectSource": SelectSourceOnboardingStep(),
    "rapla": ScheduleUrlOnboardingStep(
      ScheduleUrlViewModel.rapla(scheduleSourceProvider),
    ),
    "ical": ScheduleUrlOnboardingStep(
      ScheduleUrlViewModel.ical(scheduleSourceProvider),
    ),
    "dualis": DualisCredentialsOnboardingStep(),
    "canteenLocation": SelectCanteenLocationOnboardingStep(),
  };

  final _path = ['selectSource'];
  String get currentStep => _path.last;
  OnboardingStep get currentPage => pages[currentStep]!;
  bool get canGoBack => _path.length > 1;
  bool get isLastStep => currentPage.nextStep() == null;
  bool get currentPageValid => currentPage.viewModel().isValid;
  bool get canContinue =>
      !_isFinishing && (currentPageValid || currentPage.viewModel().canSkip);

  bool _isFinishing = false;
  bool get isFinishing => _isFinishing;

  bool _didStepForward = true;
  bool get didStepForward => _didStepForward;

  OnboardingViewModel(this.scheduleSourceProvider, this._onboardingFinished) {
    for (var page in pages.values) {
      page.viewModel().addListener(() {
        notifyIfMounted("currentPageValid");
      }, ["isValid"]);
    }

    analytics.logTutorialBegin();
    analytics.setUserProperty(name: "onboarding_finished", value: "false");
  }

  void previousPage() {
    if (_isFinishing || !canGoBack) return;
    _path.removeLast();
    _didStepForward = false;
    notifyListeners();
  }

  Future<void> nextPage() async {
    if (!canContinue) return;
    final next = currentPage.nextStep();
    if (next != null) {
      _path.add(next);
      _didStepForward = true;
      notifyListeners();
      return;
    }

    _isFinishing = true;
    notifyIfMounted('isFinishing');
    try {
      await _finishOnboarding();
    } finally {
      _isFinishing = false;
      notifyIfMounted('isFinishing');
    }
  }

  Future<void> _finishOnboarding() async {
    for (final step in _path) {
      await pages[step]!.viewModel().save();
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
