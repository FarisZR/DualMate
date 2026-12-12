import 'package:dualmate/ui/onboarding/widgets/onboarding_step_content.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/ui/onboarding/viewmodels/rapla_url_view_model.dart';
import 'package:dualmate/ui/onboarding/viewmodels/onboarding_view_model_base.dart';
import 'package:flutter/material.dart';
import 'package:property_change_notifier/property_change_notifier.dart';

class RaplaUrlPage extends StatefulWidget {
  @override
  _RaplaUrlPageState createState() => _RaplaUrlPageState();
}

class _RaplaUrlPageState extends State<RaplaUrlPage> {
  final TextEditingController _urlTextController = TextEditingController();

  @override
  void dispose() {
    _urlTextController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      PropertyChangeConsumer<OnboardingStepViewModel, String>(
        builder: (context, model, _) {
          if (model == null) return const SizedBox.shrink();
          final viewModel = model as RaplaUrlViewModel;
          final l = L.of(context);
          if (_urlTextController.text != viewModel.raplaUrl)
            _urlTextController.text = viewModel.raplaUrl;
          return OnboardingStepContent(
            title: l.onboardingRaplaPageTitle,
            description: l.onboardingRaplaPageDescription,
            child: TextField(
              controller: _urlTextController,
              keyboardType: TextInputType.url,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.link_rounded),
                suffixIcon: IconButton(
                  tooltip: l.onboardingRaplaUrlPaste,
                  icon: const Icon(Icons.content_paste_rounded),
                  onPressed: viewModel.pasteUrl,
                ),
                errorMaxLines: 3,
                errorText: viewModel.urlHasError
                    ? l.onboardingRaplaUrlInvalid
                    : null,
                hintText: l.onboardingRaplaUrlHint,
              ),
              onChanged: viewModel.setRaplaUrl,
            ),
          );
        },
      );
}
