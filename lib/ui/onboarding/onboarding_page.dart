import 'package:animations/animations.dart';
import 'package:dualmate/common/ui/viewmodels/root_view_model.dart';
import 'package:dualmate/ui/onboarding/viewmodels/onboarding_view_model.dart';
import 'package:dualmate/ui/onboarding/viewmodels/onboarding_view_model_base.dart';
import 'package:dualmate/ui/onboarding/widgets/onboarding_button_bar.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/widgets/app_mark.dart';
import 'package:flutter/material.dart';
import 'package:kiwi/kiwi.dart';
import 'package:property_change_notifier/property_change_notifier.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({Key? key}) : super(key: key);

  @override
  _OnboardingPageState createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  late final OnboardingViewModel viewModel;

  @override
  void initState() {
    super.initState();
    viewModel = OnboardingViewModel(
      KiwiContainer().resolve(),
      _onboardingFinished,
    );
  }

  @override
  void dispose() {
    viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      PropertyChangeProvider<OnboardingViewModel, String>(
        value: viewModel,
        child: PropertyChangeConsumer<OnboardingViewModel, String>(
          builder: (context, model, _) {
            if (model == null) return const SizedBox.shrink();
            final step = model.currentPage;
            return PopScope<Object?>(
              canPop: !model.canGoBack,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop) model.previousPage();
              },
              child: Scaffold(
                body: SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
                            child: Row(
                              children: [
                                const AppMark(size: 36),
                                const SizedBox(width: 12),
                                Text(
                                  L.of(context).applicationName,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: PageTransitionSwitcher(
                              reverse: !model.didStepForward,
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 260),
                              // Steps differ in height; centering them would
                              // make the title jump between steps.
                              layoutBuilder: (entries) => Stack(
                                fit: StackFit.expand,
                                children: entries,
                              ),
                              transitionBuilder:
                                  (child, animation, secondaryAnimation) =>
                                      SharedAxisTransition(
                                        animation: animation,
                                        secondaryAnimation: secondaryAnimation,
                                        transitionType:
                                            SharedAxisTransitionType.horizontal,
                                        fillColor: Theme.of(context)
                                            .scaffoldBackgroundColor,
                                        child: child,
                                      ),
                              child:
                                  PropertyChangeProvider<
                                    OnboardingStepViewModel,
                                    String
                                  >(
                                    key: ValueKey(model.currentStep),
                                    value: step.viewModel(),
                                    child: AbsorbPointer(
                                      absorbing: model.isFinishing,
                                      child: step.buildContent(context),
                                    ),
                                  ),
                            ),
                          ),
                          OnboardingButtonBar(
                            viewModel: model,
                            onNext: _advance,
                            onPrevious: model.previousPage,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );

  Future<void> _advance() async {
    FocusScope.of(context).unfocus();
    try {
      await viewModel.nextPage();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(L.of(context).timetableSaveError)));
    }
  }

  void _onboardingFinished() {
    if (!mounted) return;
    var rootProvider = PropertyChangeProvider.of<RootViewModel, String>(
      context,
    );
    rootProvider?.value.setIsOnboarding(false);

    Navigator.of(context).pushReplacementNamed("main");
  }
}
