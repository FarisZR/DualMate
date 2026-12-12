import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/schedule/ui/customization/timetable_customization_page.dart';
import 'package:flutter/material.dart';

class ScheduleEmptyState extends StatelessWidget {
  final bool unusableTimetable;
  final bool forDates;

  const ScheduleEmptyState({
    super.key,
    this.unusableTimetable = false,
    this.forDates = false,
  });

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final theme = Theme.of(context);
    final message = switch ((unusableTimetable, forDates)) {
      (true, _) => l.scheduleInvalidSourceBannerMessage,
      (_, true) => l.dateManagementEmptyStateBannerMessage,
      _ => l.scheduleEmptyStateBannerMessage,
    };
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            children: [
              CircleAvatar(
                radius: 36,
                backgroundColor: theme.colorScheme.secondaryContainer,
                foregroundColor: theme.colorScheme.onSecondaryContainer,
                child: Icon(
                  forDates
                      ? Icons.event_outlined
                      : Icons.calendar_month_outlined,
                  size: 36,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const TimetableCustomizationPage(),
                  ),
                ),
                child: Text(
                  unusableTimetable
                      ? l.scheduleInvalidSourceFix
                      : l.scheduleEmptyStateSetUrl,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
