import 'package:dualmate/canteen/model/meal.dart';
import 'package:dualmate/canteen/model/meal_type.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/widgets/app_sheet.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

final _choiceCategory = RegExp(r'Wahlessen\s*(\d)');

class MealCard extends StatelessWidget {
  static final Map<String, NumberFormat> _priceFormatters =
      <String, NumberFormat>{};

  final Meal meal;
  final bool first;
  final bool last;

  /// Reserves the type column, so names line up when only some meals of the
  /// day have a type.
  final bool showTypes;

  const MealCard({
    Key? key,
    required this.meal,
    this.first = true,
    this.last = true,
    this.showTypes = true,
  }) : super(key: key);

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
    const outer = Radius.circular(20);
    const inner = Radius.circular(4);
    final price = priceFormatter.format(meal.price);
    return Card.filled(
      color: colors.surfaceContainer,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: first ? outer : inner,
          bottom: last ? outer : inner,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: hasNotes,
        onTapHint: hasNotes ? L.of(context).canteenMealDetailsHint : null,
        child: InkWell(
          onTap: hasNotes ? () => _showDetails(context, price) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                if (showTypes) ...[
                  _MealTypes(meal.mealTypes),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: _MealHeader(meal: meal, price: price),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showDetails(BuildContext context, String price) {
    return showAppSheet<void>(
      context,
      builder: (context) => _MealDetailsSheet(meal: meal, price: price),
    );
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

/// A column of fixed width, whatever the emoji font or number of types.
class _MealTypes extends StatelessWidget {
  const _MealTypes(this.types);

  final List<MealType> types;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final width = MediaQuery.textScalerOf(context).scale(44);
    return Container(
      width: width,
      constraints: BoxConstraints(minHeight: width),
      padding: const EdgeInsets.symmetric(vertical: 6),
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: colors.surfaceContainerHighest,
        shape: const StadiumBorder(),
      ),
      child: types.isEmpty
          ? Icon(Icons.restaurant_rounded, color: colors.onSurfaceVariant)
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final type in types)
                  Text(type.emoji, style: const TextStyle(fontSize: 20)),
              ],
            ),
    );
  }
}

class _MealHeader extends StatelessWidget {
  const _MealHeader({
    required this.meal,
    required this.price,
    this.details = false,
  });

  final Meal meal;
  final String price;
  final bool details;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final category = _localizedMealCategory(context, meal.category);
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          meal.name,
          style: details
              ? theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                )
              : theme.textTheme.titleMedium,
        ),
        if (category.isNotEmpty) ...[
          SizedBox(height: details ? 4 : 2),
          Text(
            category,
            style:
                (details
                        ? theme.textTheme.bodyMedium
                        : theme.textTheme.bodySmall)
                    ?.copyWith(color: colors.onSurfaceVariant),
          ),
        ],
      ],
    );
    final badge = _Pill(
      color: colors.primaryContainer,
      child: Text(
        price,
        style: theme.textTheme.titleSmall?.copyWith(
          color: colors.onPrimaryContainer,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 200 * scale) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, const SizedBox(height: 8), badge],
          );
        }
        return Row(
          crossAxisAlignment: details
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            Expanded(child: title),
            const SizedBox(width: 12),
            badge,
          ],
        );
      },
    );
  }
}

class _MealDetailsSheet extends StatelessWidget {
  final Meal meal;
  final String price;

  const _MealDetailsSheet({required this.meal, required this.price});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l = L.of(context);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: sheetPadding,
          children: [
            _MealHeader(meal: meal, price: price, details: true),
            const SizedBox(height: 20),
            DecoratedBox(
              decoration: BoxDecoration(
                color: sheetCardColor(context),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.canteenMealNotesTitle,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final note in meal.notes)
                          _Pill(
                            color: colors.surfaceContainerHighest,
                            child: Text(note),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(color: color, shape: const StadiumBorder()),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: child,
      ),
    );
  }
}
