import 'package:dualmate/common/ui/widgets/app_sheet.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/date_management/model/date_entry.dart';
import 'package:flutter/material.dart';

class DateDetailBottomSheet extends StatelessWidget {
  final DateEntry dateEntry;

  const DateDetailBottomSheet({super.key, required this.dateEntry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final start = dateEntry.start;
    final end = dateEntry.end;
    final dates = MaterialLocalizations.of(context);
    String time(DateTime date) => dates.formatTimeOfDay(
      TimeOfDay.fromDateTime(date),
      alwaysUse24HourFormat: true,
    );
    String format(DateTime date) => [
      dates.formatShortDate(date),
      if (!isAtMidnight(date)) time(date),
    ].join(' · ');
    final details = [
      format(start),
      if (end.isAfter(start))
        DateUtils.isSameDay(start, end) ? time(end) : format(end),
    ].join(' – ');
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: sheetPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetTitle(dateEntry.description),
            const SizedBox(height: 12),
            Text(
              details,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            if (dateEntry.room.trim().isNotEmpty)
              Text(dateEntry.room, style: theme.textTheme.titleMedium),
            if (dateEntry.comment.trim().isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(dateEntry.comment, style: theme.textTheme.bodyLarge),
            ],
          ],
        ),
      ),
    );
  }
}
