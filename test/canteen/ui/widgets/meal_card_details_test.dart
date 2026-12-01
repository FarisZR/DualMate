import 'package:dualmate/canteen/model/meal.dart';
import 'package:dualmate/canteen/model/meal_type.dart';
import 'package:dualmate/canteen/ui/widgets/meal_card.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) => MaterialApp(
  localizationsDelegates: const [
    LocalizationDelegate(),
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  supportedLocales: const [Locale('en'), Locale('de')],
  home: Scaffold(body: child),
);

void main() {
  final meal = Meal(
    date: DateTime(2026, 12, 1),
    name: 'Bowl',
    category: 'Wahlessen 1',
    price: 4.5,
    notes: const ['Kr', 'Ei', 'En', 'So', 'Se', 'mit Gelatine'],
    mealTypes: const [MealType.vegetarian],
  );

  testWidgets('the card keeps a short summary', (tester) async {
    await tester.pumpWidget(_app(MealCard(meal: meal)));
    expect(find.text('Kr · Ei · En · So · …'), findsOneWidget);
  });

  testWidgets('tapping the card lists every allergen with its legend', (
    tester,
  ) async {
    await tester.pumpWidget(_app(MealCard(meal: meal)));

    await tester.tap(find.byType(MealCard));
    await tester.pumpAndSettle();

    final sheet = find.byType(MealDetailsSheet);
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(of: sheet, matching: find.text('Choice 1')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('Allergens and additives')),
      findsOneWidget,
    );
    for (final text in [
      'Krebstiere',
      'Eier',
      'En',
      'Soja',
      'Sellerie',
      'mit Gelatine',
    ]) {
      expect(
        find.descendant(of: sheet, matching: find.text(text)),
        findsOneWidget,
        reason: text,
      );
    }
  });

  testWidgets('a meal without notes is not tappable', (tester) async {
    await tester.pumpWidget(
      _app(
        MealCard(
          meal: Meal(
            date: DateTime(2026, 12, 1),
            name: 'Soup',
            category: 'Soup',
            price: 1.2,
            notes: const [],
            mealTypes: const [],
          ),
        ),
      ),
    );
    await tester.tap(find.byType(MealCard));
    await tester.pumpAndSettle();
    expect(find.byType(MealDetailsSheet), findsNothing);
  });
}
