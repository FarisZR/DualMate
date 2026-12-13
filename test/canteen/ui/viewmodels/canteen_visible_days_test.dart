import 'package:dualmate/canteen/business/canteen_provider.dart';
import 'package:dualmate/canteen/model/canteen_location.dart';
import 'package:dualmate/canteen/model/daily_menu.dart';
import 'package:dualmate/canteen/model/meal.dart';
import 'package:dualmate/canteen/ui/viewmodels/canteen_view_model.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test_canteen_location_service.dart';
import '../canteen_ui_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('returns only days with actual meal content as visible days', () async {
    final monday = DateTime(2026, 2, 9);
    final weekStart = toStartOfWeek(monday);
    final tuesday = weekStart.add(const Duration(days: 1));
    final thursday = weekStart.add(const Duration(days: 3));

    final provider = _FakeCanteenProvider({
      weekStart: _buildMenus(weekStart, <DateTime>{tuesday, thursday}),
    });
    final model = CanteenViewModel(provider, TestCanteenLocationService());
    addTearDown(model.dispose);

    await model.loadWeek(weekStart);

    expect(model.visibleContentDays, <DateTime>[tuesday, thursday]);
  });

  test('clamps target date to nearest visible content day', () async {
    final monday = DateTime(2026, 2, 9);
    final weekStart = toStartOfWeek(monday);
    final tuesday = weekStart.add(const Duration(days: 1));
    final thursday = weekStart.add(const Duration(days: 3));

    final provider = _FakeCanteenProvider({
      weekStart: _buildMenus(weekStart, <DateTime>{tuesday, thursday}),
    });
    final model = CanteenViewModel(provider, TestCanteenLocationService());
    addTearDown(model.dispose);

    await model.loadWeek(weekStart);

    expect(model.nearestVisibleContentDay(weekStart), tuesday);
    expect(
      model.nearestVisibleContentDay(weekStart.add(const Duration(days: 4))),
      thursday,
    );
  });

  test(
    'ignores menu update callbacks captured before location changes',
    () async {
      final monday = DateTime(2026, 2, 9);
      final weekStart = toStartOfWeek(monday);
      final tuesday = weekStart.add(const Duration(days: 1));
      final oldLocationMenus = _buildMenus(weekStart, <DateTime>{tuesday});
      final locationService = TestCanteenLocationService();
      final provider = _FakeCanteenProvider({weekStart: oldLocationMenus});
      final model = CanteenViewModel(provider, locationService);
      addTearDown(model.dispose);

      model.initialize();
      await Future<void>.delayed(Duration.zero);
      final staleCallback = provider.callbacks.single;

      await locationService.setSelectedLocation(
        CanteenLocations.fromId('mannheim_mensaria_metropol'),
      );
      await model.reloadSelectedLocation();

      await staleCallback(
        oldLocationMenus,
        weekStart,
        weekStart.add(const Duration(days: 5)),
      );

      expect(model.hasWeekData(weekStart), isFalse);
      expect(model.visibleContentDays, isEmpty);
    },
  );

  test(
    'reloads selected location when shared location service changes',
    () async {
      final monday = DateTime(2026, 2, 9);
      final weekStart = toStartOfWeek(monday);
      final tuesday = weekStart.add(const Duration(days: 1));
      final locationService = TestCanteenLocationService();
      final provider = _FakeCanteenProvider({
        weekStart: _buildMenus(weekStart, <DateTime>{tuesday}),
      });
      final model = CanteenViewModel(provider, locationService);
      addTearDown(model.dispose);

      model.initialize();
      await model.loadWeek(weekStart, allowNetworkRefresh: false);
      expect(model.hasWeekData(weekStart), isTrue);
      expect(model.visibleContentDays, <DateTime>[tuesday]);

      final nextLocation = CanteenLocations.fromId(
        'mannheim_mensaria_metropol',
      );
      await locationService.setSelectedLocation(nextLocation);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(model.selectedLocation, nextLocation);
      expect(model.hasWeekData(weekStart), isFalse);
      expect(model.visibleContentDays, isEmpty);
    },
  );
}

List<DailyMenu> _buildMenus(DateTime weekStart, Set<DateTime> mealDays) {
  return List.generate(5, (index) {
    final day = toStartOfDay(weekStart.add(Duration(days: index)));
    final hasMeals = mealDays.contains(day);

    return DailyMenu(
      date: day,
      meals: hasMeals
          ? <Meal>[
              Meal(
                date: day,
                name: 'Meal_${day.day}',
                category: 'Wahlessen 1',
                price: 3.5,
                notes: const <String>[],
                mealTypes: const [],
              ),
            ]
          : <Meal>[],
    );
  });
}

class _FakeCanteenProvider extends TestCanteenProvider {
  final Map<DateTime, List<DailyMenu>> _menusByWeek;

  List<CanteenMenuUpdatedCallback> get callbacks =>
      List.unmodifiable(menuCallbacks);

  _FakeCanteenProvider(this._menusByWeek);

  @override
  Future<List<DailyMenu>> getCachedWeek(DateTime date) async {
    return _menusForWeek(date);
  }

  @override
  Future<List<DailyMenu>> refreshWeek(
    DateTime date, [
    CancellationToken? cancellationToken,
  ]) async {
    final menus = _menusForWeek(date);
    await notifyMenuUpdated(menus, toStartOfWeek(date));
    return menus;
  }

  @override
  Future<List<DailyMenu>> refreshWeekIfStale(
    DateTime date, {
    Duration staleAfter = const Duration(hours: 2),
    CancellationToken? cancellationToken,
    bool prefetchNextWeek = true,
  }) async {
    return refreshWeek(date, cancellationToken);
  }

  List<DailyMenu> _menusForWeek(DateTime date) {
    final weekStart = toStartOfWeek(date);
    return _menusByWeek[weekStart] ?? emptyCanteenWeek(weekStart);
  }
}
