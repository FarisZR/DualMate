import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/ui/widgets/enter_dualis_credentials_dialog.dart';
import 'package:dualmate/schedule/ui/widgets/enter_ical_url.dart';
import 'package:dualmate/schedule/ui/widgets/enter_rapla_url_dialog.dart';
import 'package:dualmate/schedule/ui/widgets/schedule_source_change_confirmation.dart';
import 'package:dualmate/common/ui/widgets/grouped_list.dart';
import 'package:flutter/material.dart';
import 'package:kiwi/kiwi.dart';

class SelectSourceDialog {
  final PreferencesProvider _preferencesProvider;
  final ScheduleSourceProvider _scheduleSourceProvider;

  late ScheduleSourceType _currentScheduleSource;

  SelectSourceDialog(this._preferencesProvider, this._scheduleSourceProvider);

  Future<void> show(BuildContext context) async {
    _currentScheduleSource =
        (await _scheduleSourceProvider.loadTimetables())
            .sources
            .firstOrNull
            ?.type ??
        ScheduleSourceType.None;

    if (!context.mounted) return;
    final selectedType = await showModalBottomSheet<ScheduleSourceType>(
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      context: context,
      builder: (context) => _buildSheet(context),
    );

    if (selectedType == null || !context.mounted) {
      return;
    }

    await _configureSelectedSource(selectedType, context);
  }

  Widget _buildSheet(BuildContext context) {
    final l = L.of(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.onboardingScheduleSourceTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(l.onboardingScheduleSourceDescription),
            const SizedBox(height: 16),
            GroupedList(
              children: [
                for (final option in [
                  (
                    ScheduleSourceType.Rapla,
                    l.scheduleSourceTypeRapla,
                    Icons.calendar_month_outlined,
                  ),
                  (
                    ScheduleSourceType.Dualis,
                    l.scheduleSourceTypeDualis,
                    Icons.school_outlined,
                  ),
                  (
                    ScheduleSourceType.Ical,
                    l.scheduleSourceTypeIcal,
                    Icons.link_rounded,
                  ),
                  (
                    ScheduleSourceType.None,
                    l.scheduleSourceTypeNone,
                    Icons.event_busy_outlined,
                  ),
                ])
                  ListTile(
                    leading: Icon(option.$3),
                    title: Text(option.$2),
                    selected: option.$1 == _currentScheduleSource,
                    trailing: option.$1 == _currentScheduleSource
                        ? const Icon(Icons.check_rounded)
                        : null,
                    onTap: () => Navigator.pop(context, option.$1),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _configureSelectedSource(
    ScheduleSourceType type,
    BuildContext context,
  ) async {
    switch (type) {
      case ScheduleSourceType.None:
        final previousSourceIdentity =
            _scheduleSourceProvider.currentSourceIdentity;
        if (!await ScheduleSourceChangeConfirmation.confirmIfNeeded(
          context: context,
          sourceProvider: _scheduleSourceProvider,
          nextType: ScheduleSourceType.None,
          nextIdentityValue: '',
        )) {
          return;
        }
        await _scheduleSourceProvider.setupWithoutSchedule();
        await ScheduleSourceChangeConfirmation.finishCommittedChange(
          sourceProvider: _scheduleSourceProvider,
          previousSourceIdentity: previousSourceIdentity,
        );
        break;
      case ScheduleSourceType.Rapla:
        await EnterRaplaUrlDialog(_scheduleSourceProvider).show(context);
        break;
      case ScheduleSourceType.Dualis:
        await EnterDualisCredentialsDialog(
          _preferencesProvider,
          KiwiContainer().resolve(),
        ).show(context);
        break;
      case ScheduleSourceType.Ical:
        await EnterIcalDialog(_scheduleSourceProvider).show(context);
        break;
    }
  }
}
