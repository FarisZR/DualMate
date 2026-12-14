import 'package:dualmate/ui/onboarding/widgets/onboarding_step_content.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/ui/onboarding/viewmodels/schedule_url_view_model.dart';
import 'package:dualmate/ui/onboarding/viewmodels/onboarding_view_model_base.dart';
import 'package:flutter/material.dart';
import 'package:property_change_notifier/property_change_notifier.dart';

class ScheduleUrlPage extends StatefulWidget {
  const ScheduleUrlPage({super.key});

  @override
  State<ScheduleUrlPage> createState() => _ScheduleUrlPageState();
}

class _ScheduleUrlPageState extends State<ScheduleUrlPage> {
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
          final viewModel = model as ScheduleUrlViewModel;
          final l = L.of(context);
          final isRapla = viewModel.type == ScheduleSourceType.Rapla;
          if (_urlTextController.text != viewModel.url)
            _urlTextController.text = viewModel.url;
          return OnboardingStepContent(
            title: isRapla
                ? l.onboardingRaplaPageTitle
                : l.onboardingIcalPageTitle,
            description: isRapla
                ? l.onboardingRaplaPageDescription
                : l.onboardingIcalPageDescription,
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
                    ? (isRapla
                          ? l.onboardingRaplaUrlInvalid
                          : l.onboardingIcalUrlInvalid)
                    : null,
                hintText: isRapla
                    ? l.onboardingRaplaUrlHint
                    : l.onboardingIcalUrlHint,
              ),
              onChanged: viewModel.setUrl,
            ),
          );
        },
      );
}
