import 'package:dualmate/canteen/data/canteen_meal_entity.dart';
import 'package:dualmate/canteen/model/meal.dart';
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
  testWidgets('tapping the card lists stored notes without guessing a legend', (
    tester,
  ) async {
    final meal = CanteenMealEntity.fromMap({
      'date': DateTime(2026, 12, 1).millisecondsSinceEpoch,
      'name': 'Bowl',
      'category': 'Wahlessen 1',
      'price': 4.5,
      'notes': '["Kr","Ei","Erdnuss","So","Se","mit Gelatine"]',
    }).asMeal();
    await tester.pumpWidget(_app(MealCard(meal: meal)));
    expect(find.text('Kr · Ei · Erdnuss · So · …'), findsOneWidget);

    await tester.tap(find.byType(MealCard));
    await tester.pumpAndSettle();

    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(of: sheet, matching: find.text('Choice 1')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: sheet,
        matching: find.text('Allergens and additives'),
      ),
      findsOneWidget,
    );
    for (final text in ['Kr', 'Ei', 'Erdnuss', 'So', 'Se', 'mit Gelatine']) {
      expect(
        find.descendant(of: sheet, matching: find.text(text)),
        findsOneWidget,
        reason: text,
      );
    }
    expect(find.text('Sellerie'), findsNothing);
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
    expect(find.byType(BottomSheet), findsNothing);
  });
}
