import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/ui/onboarding/viewmodels/onboarding_view_model.dart';
import 'package:flutter/material.dart';

class OnboardingButtonBar extends StatelessWidget {
  final OnboardingViewModel viewModel;
  final VoidCallback onNext;
  final VoidCallback onPrevious;

  const OnboardingButtonBar({
    Key? key,
    required this.viewModel,
    required this.onNext,
    required this.onPrevious,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final canSkip =
        viewModel.pages[viewModel.currentStep]?.viewModel().canSkip ?? false;
    final skip = !viewModel.currentPageValid && canSkip;
    final text = skip
        ? l.onboardingSkipButton
        : viewModel.isLastStep
        ? l.onboardingFinishButton
        : l.onboardingNextButton;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 24, 16),
      child: OverflowBar(
        alignment: viewModel.stepIndex == 0
            ? MainAxisAlignment.end
            : MainAxisAlignment.spaceBetween,
        spacing: 8,
        overflowSpacing: 8,
        children: [
          if (viewModel.stepIndex > 0)
            TextButton.icon(
              onPressed: onPrevious,
              icon: const Icon(Icons.arrow_back_rounded),
              label: Text(l.onboardingBackButton),
            ),
          FilledButton.icon(
            key: const ValueKey('onboarding_continue'),
            onPressed: viewModel.currentPageValid || canSkip ? onNext : null,
            iconAlignment: IconAlignment.end,
            icon: Icon(
              viewModel.isLastStep
                  ? Icons.check_rounded
                  : Icons.arrow_forward_rounded,
            ),
            label: Text(text),
          ),
        ],
      ),
    );
  }
}
