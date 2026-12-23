import 'package:dualmate/canteen/model/canteen_filter.dart';
import 'package:dualmate/canteen/model/daily_menu.dart';
import 'package:dualmate/canteen/model/meal.dart';
import 'package:dualmate/canteen/model/meal_type.dart';
import 'package:dualmate/canteen/ui/viewmodels/canteen_render_state.dart';
import 'package:dualmate/canteen/ui/viewmodels/canteen_view_model.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test_canteen_location_service.dart';
import '../canteen_ui_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'caches filtered meals per day and invalidates replaced week data',
    () async {
      final weekStart = DateTime(2026, 7, 13);
      final provider = _RenderStateProvider(_menusForWeek(weekStart));
      final model = CanteenViewModel(provider, TestCanteenLocationService());
      addTearDown(model.dispose);
      var weekStateNotifications = 0;
      model.addListener((String? property) {
        if (property == CanteenViewModel.weekStateProperty) {
          weekStateNotifications++;
        }
      }, const [CanteenViewModel.weekStateProperty]);

      await model.loadWeek(weekStart, allowNetworkRefresh: false);
      expect(weekStateNotifications, 2);

      final allMeals = model.mealsForDay(weekStart, weekStart);
      expect(
        identical(allMeals, model.mealsForDay(weekStart, weekStart)),
        isTrue,
      );
      expect(
        identical(
          allMeals,
          model.mealsForDay(
            weekStart.add(const Duration(hours: 12)),
            weekStart,
          ),
        ),
        isTrue,
      );

      model.setFilter(CanteenFilter.vegan);
      final veganMeals = model.mealsForDay(weekStart, weekStart);
      expect(veganMeals.map((meal) => meal.name), <String>['vegan meal']);
      expect(
        identical(veganMeals, model.mealsForDay(weekStart, weekStart)),
        isTrue,
      );

      model.setFilter(CanteenFilter.all);
      expect(
        identical(allMeals, model.mealsForDay(weekStart, weekStart)),
        isTrue,
      );

      provider.menus = _menusForWeek(weekStart, mealPrefix: 'Replacement');
      await model.loadWeek(
        weekStart,
        forceRefresh: true,
        allowNetworkRefresh: false,
      );

      final replacementMeals = model.mealsForDay(weekStart, weekStart);
      expect(replacementMeals.map((meal) => meal.name), <String>[
        'Replacement pork meal',
        'Replacement vegan meal',
      ]);
      expect(identical(allMeals, replacementMeals), isFalse);
      expect(
        identical(model.visibleContentDays, model.visibleContentDays),
        isTrue,
      );
    },
  );

  test('exposes immutable weekly render data', () async {
    final weekStart = DateTime(2026, 7, 13);
    final model = CanteenViewModel(
      _RenderStateProvider(_menusForWeek(weekStart)),
      TestCanteenLocationService(),
    );
    addTearDown(model.dispose);

    await model.loadWeek(weekStart, allowNetworkRefresh: false);

    final contentDays = model.contentDaysForWeek(weekStart);
    expect(() => contentDays.add(weekStart), throwsUnsupportedError);
    expect(contentDays, <DateTime>[weekStart]);
  });

  test('day render-state equality uses meal-list identity', () {
    final date = DateTime(2026, 7, 13);
    final meal = _meal(date, 'meal');
    final meals = <Meal>[meal];
    final first = CanteenDayRenderState(
      date: date,
      meals: meals,
      hasWeekData: true,
      isLoading: false,
      error: null,
      lastUpdated: null,
    );
    final sameIdentity = CanteenDayRenderState(
      date: date,
      meals: meals,
      hasWeekData: true,
      isLoading: false,
      error: null,
      lastUpdated: null,
    );
    final copiedList = CanteenDayRenderState(
      date: date,
      meals: <Meal>[meal],
      hasWeekData: true,
      isLoading: false,
      error: null,
      lastUpdated: null,
    );

    expect(first, sameIdentity);
    expect(first.hashCode, sameIdentity.hashCode);
    expect(first, isNot(copiedList));
  });

  test('week snapshots reuse meals and propagate status changes', () {
    final weekStart = DateTime(2026, 7, 13);
    final meal = _meal(weekStart, 'meal');
    final first = CanteenWeekRenderState.fromMenus(weekStart, <DailyMenu>[
      DailyMenu(date: weekStart, meals: <Meal>[meal]),
    ]);
    final refreshed = CanteenWeekRenderState.fromMenus(weekStart, <DailyMenu>[
      DailyMenu(date: weekStart, meals: <Meal>[meal]),
    ], previous: first);

    expect(
      identical(
        first.dayFor(weekStart)!.meals,
        refreshed.dayFor(weekStart)!.meals,
      ),
      isTrue,
    );

    final updatedAt = DateTime(2026, 7, 13, 12);
    final loading = first.copyWith(
      isLoading: true,
      error: 'offline',
      lastUpdated: updatedAt,
    );
    expect(loading.isLoading, isTrue);
    expect(loading.error, 'offline');
    expect(loading.lastUpdated, updatedAt);
    for (final day in loading.days) {
      expect(day.isLoading, isTrue);
      expect(day.error, 'offline');
      expect(day.lastUpdated, updatedAt);
    }

    final unchanged = loading.copyWith();
    expect(unchanged.error, 'offline');
    expect(unchanged.lastUpdated, updatedAt);

    final cleared = loading.copyWith(error: null, lastUpdated: null);
    expect(cleared.error, isNull);
    expect(cleared.lastUpdated, isNull);
    expect(cleared.days.every((day) => day.error == null), isTrue);
    expect(cleared.days.every((day) => day.lastUpdated == null), isTrue);
  });

  test('day content equality ignores hidden status when meals are visible', () {
    final date = DateTime(2026, 7, 13);
    final meals = <Meal>[_meal(date, 'meal')];
    final visible = CanteenDayContentState(
      day: CanteenDayRenderState(
        date: date,
        meals: meals,
        hasWeekData: true,
        isLoading: false,
        error: null,
        lastUpdated: null,
      ),
      filter: CanteenFilter.all,
      meals: meals,
    );
    final visibleWithBackgroundStatus = CanteenDayContentState(
      day: CanteenDayRenderState(
        date: date,
        meals: meals,
        hasWeekData: true,
        isLoading: true,
        error: null,
        lastUpdated: DateTime(2026, 7, 13, 12),
      ),
      filter: CanteenFilter.all,
      meals: meals,
    );
    CanteenDayContentState failed({required bool isLoading}) =>
        CanteenDayContentState(
          day: CanteenDayRenderState(
            date: date,
            meals: meals,
            hasWeekData: true,
            isLoading: isLoading,
            error: 'offline',
            lastUpdated: null,
          ),
          filter: CanteenFilter.all,
          meals: meals,
        );

    // The failure notice and its Retry appear above the visible meals.
    expect(failed(isLoading: false), isNot(visible));
    expect(failed(isLoading: true), isNot(failed(isLoading: false)));
    expect(visible, visibleWithBackgroundStatus);
    expect(visible.hashCode, visibleWithBackgroundStatus.hashCode);

    final emptyMeals = <Meal>[];
    final empty = CanteenDayContentState(
      day: CanteenDayRenderState(
        date: date,
        meals: emptyMeals,
        hasWeekData: true,
        isLoading: false,
        error: null,
        lastUpdated: null,
      ),
      filter: CanteenFilter.all,
      meals: emptyMeals,
    );
    final emptyLoading = CanteenDayContentState(
      day: CanteenDayRenderState(
        date: date,
        meals: emptyMeals,
        hasWeekData: true,
        isLoading: true,
        error: null,
        lastUpdated: null,
      ),
      filter: CanteenFilter.all,
      meals: emptyMeals,
    );

    expect(empty, isNot(emptyLoading));
  });
}

Meal _meal(DateTime date, String name) {
  return Meal(
    date: date,
    name: name,
    category: 'Main dish',
    price: 3.5,
    notes: const [],
    mealTypes: const [MealType.vegan],
  );
}

List<DailyMenu> _menusForWeek(DateTime weekStart, {String mealPrefix = ''}) {
  final day = toStartOfDay(weekStart);
  final prefix = mealPrefix.isEmpty ? '' : '$mealPrefix ';
  return List<DailyMenu>.generate(5, (index) {
    final date = day.add(Duration(days: index));
    if (index != 0) return DailyMenu(date: date, meals: const []);
    return DailyMenu(
      date: date,
      meals: <Meal>[
        Meal(
          date: date,
          name: '${prefix}pork meal',
          category: 'Main dish',
          price: 3.5,
          notes: const [],
          mealTypes: const [MealType.pork],
        ),
        Meal(
          date: date,
          name: '${prefix}vegan meal',
          category: 'Main dish',
          price: 3.5,
          notes: const [],
          mealTypes: const [MealType.vegan],
        ),
      ],
    );
  });
}

class _RenderStateProvider extends TestCanteenProvider {
  List<DailyMenu> menus;

  _RenderStateProvider(this.menus);

  @override
  Future<List<DailyMenu>> getCachedWeek(DateTime date) async => menus;

  @override
  Future<List<DailyMenu>> refreshWeek(
    DateTime date, [
    CancellationToken? cancellationToken,
  ]) async => menus;
}
