import 'package:dualmate/date_management/ui/widgets/dates_render_data.dart';
import 'package:flutter/material.dart';

/// Lazy replacement for the eager DataTable used by the DH-Mine dates view.
class DhMineDatesTable extends StatelessWidget {
  final List<DateEntryRenderData> entries;
  final ValueChanged<DateEntryRenderData> onEntryTap;
  final int dataKeyIndex;

  const DhMineDatesTable({
    Key? key,
    required this.entries,
    required this.onEntryTap,
    required this.dataKeyIndex,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView.builder(
      key: const Key('dhmine_dates_list'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        return Padding(
          key: ValueKey('dhmine_date_row_${dataKeyIndex}_$index'),
          padding: const EdgeInsets.only(bottom: 2),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 6,
            ),
            tileColor: colors.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(index == 0 ? 20 : 4),
                bottom: Radius.circular(index == entries.length - 1 ? 20 : 4),
              ),
            ),
            title: Text(
              entry.entry.description,
              style: entry.isPast
                  ? TextStyle(
                      decoration: TextDecoration.lineThrough,
                      color: colors.onSurfaceVariant,
                    )
                  : null,
            ),
            subtitle: Text([entry.dateText, ?entry.timeText].join(' · ')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => onEntryTap(entry),
          ),
        );
      },
    );
  }
}
