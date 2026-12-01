import 'package:dualmate/canteen/model/meal.dart';
import 'package:dualmate/canteen/service/allergen_legend.dart';
import 'package:dualmate/canteen/ui/widgets/meal_type_badge.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class MealCard extends StatelessWidget {
  static final Map<String, NumberFormat> _priceFormatters =
      <String, NumberFormat>{};

  final Meal meal;

  const MealCard({Key? key, required this.meal}) : super(key: key);

  @override
  Widget build(BuildContext context) {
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
        onTapHint: meal.notes.isEmpty
            ? null
            : L.of(context).canteenMealDetailsHint,
        child: InkWell(
          // The card shows a short summary; the sheet lists every allergen.
          onTap: meal.notes.isEmpty ? null : () => _showDetails(context),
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
                            localizedMealCategory(context, meal.category),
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
                if (meal.notes.isNotEmpty) ...[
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
      builder: (context) => MealDetailsSheet(meal: meal),
    );
  }

  String _notesText() {
    var notes = meal.notes.take(4).toList();
    var text = notes.join(" · ");
    if (meal.notes.length > notes.length) {
      text = "$text · …";
    }
    return text;
  }
}

/// "Wahlessen 1" is shown as the localized "Choice 1"; other categories keep
/// the canteen's wording.
String localizedMealCategory(BuildContext context, String category) {
  var match = RegExp(r"Wahlessen\s*(\d)").firstMatch(category);
  if (match != null) {
    return L
        .of(context)
        .canteenCategoryWahlessen
        .replaceFirst("%0", match.group(1) ?? "");
  }

  return category;
}

/// Every allergen and additive of a meal, with the canteen's code legend
/// where one is known.
class MealDetailsSheet extends StatelessWidget {
  final Meal meal;

  const MealDetailsSheet({super.key, required this.meal});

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
              localizedMealCategory(context, meal.category),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 24),
            Text(l.canteenMealNotesTitle, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            for (final note in meal.notes)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: AllergenLegend.resolve(note) == null
                    ? null
                    : SizedBox(
                        width: 40,
                        child: Text(note, style: theme.textTheme.labelLarge),
                      ),
                title: Text(AllergenLegend.resolve(note) ?? note),
              ),
          ],
        ),
      ),
    );
  }
}
