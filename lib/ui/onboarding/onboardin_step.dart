import 'package:dualmate/ui/onboarding/viewmodels/dualis_login_view_model.dart';
import 'package:dualmate/ui/onboarding/viewmodels/onboarding_view_model_base.dart';
import 'package:dualmate/ui/onboarding/viewmodels/schedule_url_view_model.dart';
import 'package:dualmate/ui/onboarding/viewmodels/select_canteen_location_view_model.dart';
import 'package:dualmate/ui/onboarding/viewmodels/select_source_view_model.dart';
import 'package:dualmate/ui/onboarding/widgets/dualis_login_page.dart';
import 'package:dualmate/ui/onboarding/widgets/schedule_url_page.dart';
import 'package:dualmate/ui/onboarding/widgets/select_canteen_location_page.dart';
import 'package:dualmate/ui/onboarding/widgets/select_source_page.dart';
import 'package:flutter/cupertino.dart';
import 'package:kiwi/kiwi.dart';

abstract class OnboardingStep {
  Widget buildContent(BuildContext context);

  OnboardingStepViewModel viewModel();

  String? nextStep();
}

class SelectSourceOnboardingStep extends OnboardingStep {
  final SelectSourceViewModel _viewModel = SelectSourceViewModel();

  @override
  Widget buildContent(BuildContext context) {
    return SelectSourcePage();
  }

  @override
  String? nextStep() {
    return _viewModel.nextStep();
  }

  @override
  OnboardingStepViewModel viewModel() {
    return _viewModel;
  }
}

class DualisCredentialsOnboardingStep extends OnboardingStep {
  final DualisLoginViewModel _viewModel = DualisLoginViewModel(
    KiwiContainer().resolve(),
    KiwiContainer().resolve(),
  );

  @override
  Widget buildContent(BuildContext context) {
    return DualisLoginCredentialsPage();
  }

  @override
  String? nextStep() {
    return "canteenLocation";
  }

  @override
  OnboardingStepViewModel viewModel() {
    return _viewModel;
  }
}

class SelectCanteenLocationOnboardingStep extends OnboardingStep {
  final SelectCanteenLocationViewModel _viewModel =
      SelectCanteenLocationViewModel(KiwiContainer().resolve());

  @override
  Widget buildContent(BuildContext context) {
    return const SelectCanteenLocationPage();
  }

  @override
  String? nextStep() {
    return null;
  }

  @override
  OnboardingStepViewModel viewModel() {
    return _viewModel;
  }
}

class ScheduleUrlOnboardingStep extends OnboardingStep {
  ScheduleUrlOnboardingStep(this._viewModel);

  final ScheduleUrlViewModel _viewModel;

  @override
  Widget buildContent(BuildContext context) {
    return const ScheduleUrlPage();
  }

  @override
  String? nextStep() {
    return "dualis";
  }

  @override
  OnboardingStepViewModel viewModel() {
    return _viewModel;
  }
}
