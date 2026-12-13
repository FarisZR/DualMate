import 'package:dualmate/canteen/business/canteen_provider.dart';
import 'package:dualmate/canteen/data/canteen_meal_repository.dart';
import 'package:dualmate/canteen/model/daily_menu.dart';
import 'package:dualmate/canteen/model/meal.dart';
import 'package:dualmate/canteen/service/canteen_scraper.dart';
import 'package:dualmate/canteen/service/dhbw_app_canteen_source.dart';
import 'package:dualmate/common/data/database_access.dart';
import 'package:dualmate/common/util/date_utils.dart';

import '../test_canteen_location_service.dart';

/// [DatabaseAccess] that has no rows and never opens a database.
class EmptyDatabaseAccess extends DatabaseAccess {
  @override
  Future<List<Map<String, dynamic>>> queryRows(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<dynamic>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async => <Map<String, dynamic>>[];

  @override
  Future<List<Map<String, dynamic>>> rawQuery(
    String sql,
    List<dynamic> parameters,
  ) async => <Map<String, dynamic>>[];

  @override
  Future<int> deleteWhere(
    String table, {
    String? where,
    List<dynamic>? whereArgs,
  }) async => 0;
}

/// [CanteenProvider] on empty storage that records menu update callbacks.
///
/// Tests subclass it and override the cache and network methods they need.
class TestCanteenProvider extends CanteenProvider {
  final List<CanteenMenuUpdatedCallback> menuCallbacks = [];

  TestCanteenProvider()
    : super(
        CanteenMealRepository(EmptyDatabaseAccess()),
        TestCanteenLocationService(),
        CanteenScraper(),
        DhbwAppCanteenSource(),
      );

  @override
  void addMenuUpdatedCallback(CanteenMenuUpdatedCallback callback) {
    menuCallbacks.add(callback);
  }

  @override
  void removeMenuUpdatedCallback(CanteenMenuUpdatedCallback callback) {
    menuCallbacks.remove(callback);
  }

  Future<void> notifyMenuUpdated(
    List<DailyMenu> menus,
    DateTime weekStart,
  ) async {
    final weekEnd = addDays(weekStart, 5);
    for (final callback in menuCallbacks) {
      await callback(menus, weekStart, weekEnd);
    }
  }

  @override
  Future<DateTime?> lastUpdatedForWeek(DateTime date) async => null;
}

/// Monday to Friday of [weekStart] without meals.
List<DailyMenu> emptyCanteenWeek(DateTime weekStart) {
  return List.generate(
    5,
    (index) => DailyMenu(date: addDays(weekStart, index), meals: <Meal>[]),
  );
}

/// Monday to Friday of [weekStart] with a single meal on Monday.
List<DailyMenu> mondayMealCanteenWeek(DateTime weekStart) {
  return List.generate(5, (index) {
    final day = addDays(weekStart, index);
    return DailyMenu(
      date: day,
      meals: index == 0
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
