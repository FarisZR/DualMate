import 'package:dualmate/schedule/ui/customization/timetable_customization_page.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/schedule/ui/schedule_page.dart';
import 'package:dualmate/schedule/ui/viewmodels/schedule_view_model.dart';
import 'package:dualmate/schedule/ui/widgets/schedule_help_dialog.dart';
import 'package:dualmate/ui/navigation/navigation_entry.dart';
import 'package:flutter/material.dart';
import 'package:kiwi/kiwi.dart';
import 'package:property_change_notifier/property_change_notifier.dart';

class ScheduleNavigationEntry extends NavigationEntry<ScheduleViewModel> {
  @override
  String navigationLabel(BuildContext context) =>
      L.of(context).scheduleNavigationLabel;

  @override
  Widget icon(BuildContext context) =>
      const Icon(Icons.calendar_month_outlined);

  @override
  Widget selectedIcon(BuildContext context) =>
      const Icon(Icons.calendar_month_rounded);

  @override
  bool get ownsAppBar => true;

  @override
  ScheduleViewModel initViewModel() {
    return ScheduleViewModel(KiwiContainer().resolve());
  }

  @override
  Future<void> prepareSection() async {
    viewModel();
    await SchedulePage.prepareForActivation();
  }

  @override
  String title(BuildContext context) {
    return L.of(context).screenScheduleTitle;
  }

  @override
  Widget build(BuildContext context) {
    return SchedulePage();
  }

  @override
  List<Widget> appBarActions(BuildContext context) {
    final viewModel = this.viewModel();
    return [
      PropertyChangeProvider<ScheduleViewModel, String>(
        value: viewModel,
        child: PropertyChangeConsumer<ScheduleViewModel, String>(
          properties: const ["didSetupProperly"],
          builder: (BuildContext _, ScheduleViewModel? __, Set<String>? ___) =>
              viewModel.didSetupProperly
              ? Container()
              : IconButton(
                  icon: Icon(Icons.help_outline),
                  onPressed: () async {
                    await ScheduleHelpDialog().show(context);
                  },
                  tooltip: L.of(context).helpButtonTooltip,
                ),
        ),
      ),
      PropertyChangeProvider<ScheduleViewModel, String>(
        value: viewModel,
        child: PropertyChangeConsumer<ScheduleViewModel, String>(
          properties: const ["didSetupProperly"],
          builder: (BuildContext _, ScheduleViewModel? __, Set<String>? ___) =>
              IconButton(
                icon: Icon(Icons.tune),
                tooltip: L.of(context).timetableCustomize,
                onPressed: () async {
                  await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => const TimetableCustomizationPage(),
                    ),
                  );
                },
              ),
        ),
      ),
    ];
  }

  @override
  String get route => "schedule";
}
