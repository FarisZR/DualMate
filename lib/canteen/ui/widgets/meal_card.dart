import 'package:dualmate/canteen/model/meal.dart';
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
    final theme = Theme.of(context);
    final locale = L.of(context).locale.toString();
    final priceFormatter = _priceFormatters.putIfAbsent(
      locale,
      () =>
          NumberFormat.currency(locale: locale, symbol: "€", decimalDigits: 2),
    );

    final colors = theme.colorScheme;
    return Card.filled(
      color: colors.surfaceContainerLow,
      margin: EdgeInsets.zero,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(20)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: hasNotes,
        onTapHint: hasNotes ? L.of(context).canteenMealDetailsHint : null,
        child: InkWell(
          onTap: hasNotes ? () => _showDetails(context) : null,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (meal.mealTypes.isNotEmpty)
                            MealTypeBadge(mealTypes: meal.mealTypes),
                          Text(
                            _localizedMealCategory(context, meal.category),
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        color: colors.primaryContainer,
                        shape: const StadiumBorder(),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Text(
                          priceFormatter.format(meal.price),
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colors.onPrimaryContainer,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  meal.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (hasNotes) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _notesText(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Icon(
                        Icons.info_outline_rounded,
                        size: 20,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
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
      useSafeArea: true,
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
            for (final note in meal.notes)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(note),
              ),
          ],
        ),
      ),
    );
  }
}
