import 'package:dualmate/canteen/model/meal.dart';
import 'package:dualmate/canteen/service/allergen_legend.dart';
import 'package:dualmate/canteen/ui/widgets/meal_type_badge.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

final _choiceCategory = RegExp(r'Wahlessen\s*(\d)');

class MealCard extends StatelessWidget {
  static final Map<String, NumberFormat> _priceFormatters =
      <String, NumberFormat>{};

  final Meal meal;

  const MealCard({Key? key, required this.meal}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final hasNotes = meal.notes.isNotEmpty;
    final locale = L.of(context).locale.toString();
    final priceFormatter = _priceFormatters.putIfAbsent(
      locale,
      () =>
          NumberFormat.currency(locale: locale, symbol: "€", decimalDigits: 2),
    );

    var cardColor = Theme.of(context).brightness == Brightness.light
        ? const Color(0xFFE6E6E8)
        : const Color(0xFF2A2A2A);

    return Card(
      elevation: 0,
      color: cardColor,
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        onTapHint: hasNotes ? L.of(context).canteenMealDetailsHint : null,
        child: InkWell(
          onTap: hasNotes ? () => _showDetails(context) : null,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MealTypeBadge(mealTypes: meal.mealTypes),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            meal.name,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _localizedMealCategory(context, meal.category),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 12, right: 4),
                      child: Text(
                        priceFormatter.format(meal.price),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                  ],
                ),
                if (hasNotes) ...[
                  const SizedBox(height: 12),
                  Text(
                    _notesText(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showDetails(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _MealDetailsSheet(meal: meal),
    );
  }

  String _notesText() {
    const previewLength = 4;
    final preview = meal.notes.take(previewLength).join(' · ');
    return meal.notes.length > previewLength ? '$preview · …' : preview;
  }
}

/// "Wahlessen 1" is shown as the localized "Choice 1"; other categories keep
/// the canteen's wording.
String _localizedMealCategory(BuildContext context, String category) {
  final match = _choiceCategory.firstMatch(category);
  if (match != null) {
    return L
        .of(context)
        .canteenCategoryWahlessen
        .replaceFirst("%0", match.group(1) ?? "");
  }

  return category;
}

class _MealDetailsSheet extends StatelessWidget {
  final Meal meal;

  const _MealDetailsSheet({required this.meal});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = L.of(context);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          children: [
            Text(meal.name, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              _localizedMealCategory(context, meal.category),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 24),
            Text(l.canteenMealNotesTitle, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            for (final (note, name) in meal.notes.map(
              (note) => (note, AllergenLegend.resolve(note)),
            ))
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: name == null
                    ? null
                    : SizedBox(
                        width: 40,
                        child: Text(note, style: theme.textTheme.labelLarge),
                      ),
                title: Text(name ?? note),
              ),
          ],
        ),
      ),
    );
  }
}
