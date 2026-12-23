import 'dart:async';

import 'package:dualmate/canteen/business/canteen_provider.dart';
import 'package:dualmate/canteen/data/canteen_meal_repository.dart';
import 'package:dualmate/canteen/model/canteen_location.dart';
import 'package:dualmate/canteen/model/daily_menu.dart';
import 'package:dualmate/canteen/model/meal.dart';
import 'package:dualmate/canteen/service/canteen_scraper.dart';
import 'package:dualmate/canteen/service/dhbw_app_canteen_source.dart';
import 'package:dualmate/canteen/ui/viewmodels/canteen_view_model.dart';
import 'package:dualmate/common/data/database_access.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test_canteen_location_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'failed pull to refresh never replaces visible meals with an empty cache',
    () async {
      final provider = _OfflineThenOnlineProvider()..online = true;
      final model = CanteenViewModel(provider, TestCanteenLocationService());
      addTearDown(model.dispose);
      final day = DateTime(2026, 11, 30);
      await model.loadWeek(day);
      final before = model.dayContentStateFor(day);
      expect(before.meals.single.name, 'Pasta');
      provider.online = false;
      await model.loadWeek(day, forceRefresh: true);
      expect(model.dayContentStateFor(day).day.error, isNotNull);
      expect(model.visibleContentDays, [day]);
      expect(model.dayContentStateFor(day).meals, same(before.meals));
    },
  );

  test('cache is published before the network response and unchanged meals stay mounted', () async {
    final provider = _OfflineThenOnlineProvider()..online = true;
    final day = DateTime(2026, 11, 30);
    provider.cache = await provider.refreshWeek(day);
    final gate = provider.gate = Completer<void>();
    final model = CanteenViewModel(provider, TestCanteenLocationService());
    addTearDown(model.dispose);
    var sawCache = false;
    model.addListener((String? property) {
      if (model.isLoadingWeek(day) && model.visibleContentDays.isNotEmpty)
        sawCache = true;
    }, const [CanteenViewModel.weekStateProperty]);
    final load = model.loadWeek(day);
    await Future<void>.delayed(Duration.zero);
    final before = model.dayContentStateFor(day);
    gate.complete();
    await load;
    expect(sawCache, isTrue);
    expect(before.meals.single.name, 'Pasta');
    expect(model.dayContentStateFor(day), before);
  });

  test('refreshWeek reports whether the network answered', () async {
    final provider = _OfflineThenOnlineProvider();
    final model = CanteenViewModel(provider, TestCanteenLocationService());
    addTearDown(model.dispose);
    final day = DateTime(2026, 11, 30);

    // The page's own load is still running when the student pulls.
    model.primeVisibleWeek(day);
    expect(await model.refreshWeek(day), isFalse);
    provider.online = true;
    model.primeVisibleWeek(day);
    expect(await model.refreshWeek(day), isTrue);
    expect(model.dayContentStateFor(day).day.error, isNull);
  });

  test('a retry shows that it is running above the saved meals', () async {
    final provider = _OfflineThenOnlineProvider()..online = true;
    final model = CanteenViewModel(provider, TestCanteenLocationService());
    addTearDown(model.dispose);
    final day = DateTime(2026, 11, 30);
    await model.loadWeek(day);
    provider.online = false;
    await model.refreshWeek(day);

    final retrying = <bool>[];
    model.addListener(
      (String? _) => retrying.add(model.dayContentStateFor(day).isRetrying),
      const [CanteenViewModel.weekStateProperty],
    );
    provider.online = true;
    await model.refreshWeek(day);
    expect(retrying.first, isTrue);
    expect(retrying.last, isFalse);
  });

  test('reopening a week retries after a failed refresh', () async {
    final provider = _OfflineThenOnlineProvider();
    final model = CanteenViewModel(
      provider,
      TestCanteenLocationService(
        initialLocation: CanteenLocations.defaultLocation,
      ),
    );
    addTearDown(model.dispose);
    final day = DateTime(2026, 11, 30);
    final week = model.weekStartFor(day);

    model.primeVisibleWeek(day);
    await _settle(model, week);
    expect(model.dayContentStateFor(week).day.error, isNotNull);

    provider.online = true;
    model.primeVisibleWeek(day);
    await _settle(model, week);

    expect(model.dayContentStateFor(week).day.error, isNull);
    expect(model.contentDaysForWeek(week), isNotEmpty);
  });
  test('switching canteen reloads the week the page shows', () async {
    // On a Sunday the page shows Monday of the next week.
    final provider = _OfflineThenOnlineProvider()..online = true;
    final locations = TestCanteenLocationService(
      initialLocation: CanteenLocations.defaultLocation,
    );
    final model = CanteenViewModel(
      provider,
      locations,
      now: () => DateTime(2026, 11, 29, 12),
    );
    addTearDown(model.dispose);
    final monday = DateTime(2026, 11, 30);
    final shownWeek = model.weekStartFor(monday);
    model.primeVisibleWeek(monday);
    await _settle(model, shownWeek);

    await locations.setSelectedLocation(CanteenLocations.supported[1]);
    await model.reloadSelectedLocation();
    await _settle(model, shownWeek);

    expect(model.hasWeekData(shownWeek), isTrue);
    expect(model.contentDaysForWeek(shownWeek), isNotEmpty);
  });
}

Future<void> _settle(CanteenViewModel model, DateTime week) async {
  for (var i = 0; i < 50; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
    if (!model.isLoadingWeek(week)) return;
  }
}

class _OfflineThenOnlineProvider extends CanteenProvider {
  bool online = false;
  List<DailyMenu> cache = const [];
  Completer<void>? gate;

  _OfflineThenOnlineProvider()
    : super(
        CanteenMealRepository(DatabaseAccess()),
        TestCanteenLocationService(),
        CanteenScraper(),
        DhbwAppCanteenSource(),
      );

  @override
  Future<List<DailyMenu>> getCachedWeek(DateTime date) async => cache;

  @override
  Future<DateTime?> lastUpdatedForWeek(DateTime date) async => null;

  @override
  Future<List<DailyMenu>> refreshWeek(
    DateTime date, [
    CancellationToken? cancellationToken,
  ]) async {
    await gate?.future;
    if (!online) throw StateError('offline');
    final day = toStartOfWeek(date);
    return [
      DailyMenu(
        date: day,
        meals: [
          Meal(
            date: day,
            name: 'Pasta',
            category: 'Menu',
            price: 3.5,
            notes: const [],
            mealTypes: const [],
          ),
        ],
      ),
    ];
  }

  @override
  Future<List<DailyMenu>> refreshWeekIfStale(
    DateTime date, {
    Duration staleAfter = const Duration(hours: 2),
    CancellationToken? cancellationToken,
    bool prefetchNextWeek = true,
  }) => refreshWeek(date, cancellationToken);
}
