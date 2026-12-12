import 'package:dualmate/common/ui/widgets/grouped_list.dart';
import 'package:dualmate/ui/onboarding/widgets/onboarding_step_content.dart';
import 'package:dualmate/canteen/model/canteen_location.dart';
import 'package:dualmate/canteen/ui/widgets/canteen_location_subtitle.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/ui/onboarding/viewmodels/onboarding_view_model_base.dart';
import 'package:dualmate/ui/onboarding/viewmodels/select_canteen_location_view_model.dart';
import 'package:flutter/material.dart';
import 'package:property_change_notifier/property_change_notifier.dart';

class SelectCanteenLocationPage extends StatelessWidget {
  const SelectCanteenLocationPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PropertyChangeConsumer<OnboardingStepViewModel, String>(
      builder: (context, model, _) {
        if (model == null) return const SizedBox.shrink();
        final viewModel = model as SelectCanteenLocationViewModel;
        final l = L.of(context);
        return OnboardingStepContent(
          title: l.onboardingCanteenLocationTitle,
          description: l.onboardingCanteenLocationDescription,
          note: l.onboardingCanteenLocationRequired,
          child: RadioGroup<CanteenLocation>(
            groupValue: viewModel.selectedLocation,
            onChanged: (value) {
              if (value != null) viewModel.setSelectedLocation(value);
            },
            child: GroupedList(
              children: [
                for (final location in viewModel.locations)
                  RadioListTile<CanteenLocation>(
                    value: location,
                    selected: viewModel.selectedLocation == location,
                    title: Text(location.name),
                    subtitle: CanteenLocationSubtitle(location: location),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
