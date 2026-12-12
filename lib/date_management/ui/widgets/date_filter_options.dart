import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/date_management/ui/viewmodels/date_management_view_model.dart';
import 'package:flutter/material.dart';

class DateFilterOptions extends StatelessWidget {
  final DateManagementViewModel viewModel;
  const DateFilterOptions({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final model = viewModel;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _DateMenu(
                  label: l.dateManagementDropDownDatabase,
                  value: model.currentDateDatabase,
                  choices: model.allDateDatabases,
                  display: (db) => db.displayName,
                  onSelected: (db) {
                    model.setCurrentDateDatabase(db);
                    model.updateDates();
                  },
                ),
              ),
              const SizedBox(width: 8),
              _DateMenu(
                label: l.dateManagementDropDownYear,
                value: model.currentSelectedYear,
                choices: model.years,
                display: (year) => year,
                onSelected: (year) {
                  model.setCurrentSelectedYear(year);
                  model.updateDates();
                },
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            children: [
              FilterChip(
                label: Text(l.dateManagementCheckBoxFutureDates),
                selected: model.showFutureDates,
                onSelected: model.setShowFutureDates,
              ),
              FilterChip(
                label: Text(l.dateManagementCheckBoxPassedDates),
                selected: model.showPassedDates,
                onSelected: model.setShowPassedDates,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DateMenu<T> extends StatelessWidget {
  const _DateMenu({
    required this.label,
    required this.value,
    required this.choices,
    required this.display,
    required this.onSelected,
  });
  final String label;
  final T value;
  final Iterable<T> choices;
  final String Function(T) display;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      menuChildren: [
        for (final choice in choices)
          MenuItemButton(
            onPressed: () => onSelected(choice),
            trailingIcon: choice == value
                ? const Icon(Icons.check_rounded)
                : null,
            child: Text(display(choice)),
          ),
      ],
      builder: (context, controller, _) => FilledButton.tonal(
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                display(value),
                semanticsLabel: '$label, ${display(value)}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.expand_more_rounded),
          ],
        ),
      ),
    );
  }
}
