import 'package:dualmate/common/ui/widgets/grouped_list.dart';
import 'package:dualmate/ui/onboarding/widgets/onboarding_step_content.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/ui/onboarding/viewmodels/onboarding_view_model_base.dart';
import 'package:dualmate/ui/onboarding/viewmodels/select_source_view_model.dart';
import 'package:flutter/material.dart';
import 'package:property_change_notifier/property_change_notifier.dart';

class SelectSourcePage extends StatelessWidget {
  const SelectSourcePage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return PropertyChangeConsumer<OnboardingStepViewModel, String>(
      builder: (context, model, _) {
        if (model == null) return const SizedBox.shrink();
        final viewModel = model as SelectSourceViewModel;
        final l = L.of(context);
        return OnboardingStepContent(
          title: l.onboardingScheduleSourceTitle,
          description: l.onboardingScheduleSourceDescription,
          note: l.disclaimer,
          child: RadioGroup<ScheduleSourceType>(
            groupValue: viewModel.scheduleSourceType,
            onChanged: (value) {
              if (value != null) viewModel.setScheduleSourceType(value);
            },
            child: GroupedList(
              children: [
                for (final option in [
                  (ScheduleSourceType.Rapla, l.scheduleSourceTypeRapla),
                  (ScheduleSourceType.Dualis, l.scheduleSourceTypeDualis),
                  (ScheduleSourceType.Ical, l.scheduleSourceTypeIcal),
                  (ScheduleSourceType.None, l.scheduleSourceTypeNone),
                ])
                  RadioListTile<ScheduleSourceType>(
                    value: option.$1,
                    selected: viewModel.scheduleSourceType == option.$1,
                    title: Text(option.$2),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
