import 'dart:async';

import 'package:dualmate/canteen/business/canteen_provider.dart';
import 'package:dualmate/canteen/data/canteen_meal_entity.dart';
import 'package:dualmate/canteen/data/canteen_meal_repository.dart';
import 'package:dualmate/canteen/model/canteen_location.dart';
import 'package:dualmate/canteen/model/daily_menu.dart';
import 'package:dualmate/canteen/model/meal.dart';
import 'package:dualmate/canteen/model/meal_type.dart';
import 'package:dualmate/canteen/service/canteen_scraper.dart';
import 'package:dualmate/canteen/service/dhbw_app_canteen_source.dart';
import 'package:dualmate/common/data/database_access.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../test_canteen_location_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CanteenMealRepository repository;
  late DatabaseAccess access;
  setUpAll(sqfliteFfiInit);
  setUp(() async {
    final db = await DatabaseAccess.open(
      inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    addTearDown(db.close);
    access = DatabaseAccess(database: db);
    repository = CanteenMealRepository(access);
  });

  Future<void> insertLegacyMeal(Meal meal) => access.transaction(
    (tx) => tx.insert(
      CanteenMealEntity.tableName(),
      CanteenMealEntity.fromModel(meal).toMap(),
    ),
  );

  test('cached meals keep the order of the canteen menu', () async {
    final monday = DateTime(2026, 2, 9);
    const names = ['Schnitzel', 'Curry', 'Pasta', 'Apfelstrudel'];
    final revision = (await repository.initializeLocation(null, null)).revision;
    await repository.replaceWeek(monday, addDays(monday, 7), revision, [
      for (final (index, name) in names.indexed)
        Meal(
          date: monday,
          name: name,
          category: 'Linie ${names.length - index}',
          price: 3.5,
          notes: const [],
          mealTypes: const [],
        ),
    ]);
    final meals = await repository.queryMealsBetween(
      monday,
      addDays(monday, 7),
      revision: revision,
    );
    expect(meals.map((meal) => meal.name), names);
  });

  test('refreshWeekIfStale skips network when refreshed recently', () async {
    final scraper = _FakeCanteenScraper();
    final provider = CanteenProvider(
      repository,
      TestCanteenLocationService(repository: repository),
      scraper,
      DhbwAppCanteenSource(),
    );
    final monday = DateTime(2026, 2, 9);

    await provider.refreshWeekIfStale(
      monday,
      staleAfter: Duration.zero,
      prefetchNextWeek: false,
    );
    expect(scraper.loadWeekCalls, 1);

    await provider.refreshWeekIfStale(
      monday,
      staleAfter: const Duration(hours: 2),
      prefetchNextWeek: false,
    );

    expect(scraper.loadWeekCalls, 1);
  });

  test(
    'refreshWeekIfStale deduplicates concurrent same-week refresh',
    () async {
      final scraper = _FakeCanteenScraper();
      final provider = CanteenProvider(
        repository,
        TestCanteenLocationService(repository: repository),
        scraper,
        DhbwAppCanteenSource(),
      );
      final monday = DateTime(2026, 2, 9);
      final blocker = Completer<void>();

      scraper.blocker = blocker;
      final first = provider.refreshWeekIfStale(
        monday,
        staleAfter: Duration.zero,
        prefetchNextWeek: false,
      );
      final second = provider.refreshWeekIfStale(
        monday,
        staleAfter: Duration.zero,
        prefetchNextWeek: false,
      );

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(scraper.loadWeekCalls, 1);

      blocker.complete();
      await Future.wait([first, second]);
      expect(scraper.loadWeekCalls, 1);
    },
  );

  test('a foreground refresh joins a prefetch for the same week', () async {
    final monday = DateTime(2026, 2, 9);
    final nextMonday = addDays(monday, 7);
    final prefetchStarted = Completer<void>();
    final finishPrefetch = Completer<void>();
    final scraper = _FakeCanteenScraper()
      ..waitForWeek = (week) async {
        if (week != nextMonday) return;
        if (!prefetchStarted.isCompleted) prefetchStarted.complete();
        await finishPrefetch.future;
      };
    final provider = CanteenProvider(
      repository,
      TestCanteenLocationService(repository: repository),
      scraper,
      DhbwAppCanteenSource(),
    );

    await provider.refreshWeek(monday);
    await prefetchStarted.future;
    final foreground = provider.refreshWeekIfStale(
      nextMonday,
      staleAfter: Duration.zero,
      prefetchNextWeek: false,
    );
    await Future<void>.delayed(Duration.zero);
    finishPrefetch.complete();

    expect(
      (await foreground).first.meals.single.name,
      'Meal_${nextMonday.day}',
    );
    expect(scraper.loadWeekCalls, 2);
  });

  test(
    'refreshWeek tolerates callbacks removing listeners mid-notify',
    () async {
      final scraper = _FakeCanteenScraper();
      final provider = CanteenProvider(
        repository,
        TestCanteenLocationService(repository: repository),
        scraper,
        DhbwAppCanteenSource(),
      );
      final monday = DateTime(2026, 2, 9);
      final callbackOrder = <String>[];

      late final CanteenMenuUpdatedCallback secondCallback;
      secondCallback = (_, __, ___) async {
        callbackOrder.add('second');
      };

      provider.addMenuUpdatedCallback((_, __, ___) async {
        callbackOrder.add('first');
        provider.removeMenuUpdatedCallback(secondCallback);
      });
      provider.addMenuUpdatedCallback(secondCallback);

      await provider.refreshWeekIfStale(
        monday,
        staleAfter: Duration.zero,
        prefetchNextWeek: false,
      );

      expect(callbackOrder, ['first', 'second']);

      callbackOrder.clear();
      await provider.refreshWeekIfStale(
        addDays(monday, 7),
        staleAfter: Duration.zero,
        prefetchNextWeek: false,
      );
      expect(callbackOrder, ['first']);
    },
  );

  test('refreshWeek uses DHBW.app for non-Karlsruhe locations', () async {
    final scraper = _FakeCanteenScraper();
    final dhbwApp = _FakeDhbwAppSource();
    final locationService = TestCanteenLocationService(
      repository: repository,
      initialLocation: CanteenLocations.fromId('mannheim_dhbw_eppelheim'),
    );
    final provider = CanteenProvider(
      repository,
      locationService,
      scraper,
      dhbwApp,
    );
    final monday = DateTime(2026, 6, 1);

    final menus = await provider.refreshWeekIfStale(
      monday,
      staleAfter: Duration.zero,
      prefetchNextWeek: false,
    );

    expect(scraper.loadWeekCalls, 0);
    expect(dhbwApp.calls, <int>[7]);
    expect(menus.first.meals.first.name, 'DhbwAppMeal');
  });

  test(
    'getCachedWeek preserves persisted cache on provider cold start',
    () async {
      final locationService = TestCanteenLocationService(
        repository: repository,
      );
      final provider = CanteenProvider(
        repository,
        locationService,
        _FakeCanteenScraper(),
        DhbwAppCanteenSource(),
      );
      final monday = DateTime(2026, 2, 9);
      final weekStart = toStartOfWeek(monday);

      await insertLegacyMeal(
        Meal(
          date: weekStart,
          name: 'CachedMeal',
          category: 'Wahlessen 1',
          price: 3.5,
          notes: const <String>[],
          mealTypes: const <MealType>[],
        ),
      );

      final menus = await provider.getCachedWeek(monday);

      expect(menus.first.meals.first.name, 'CachedMeal');
    },
  );

  test(
    'getCachedWeek clears persisted cache when selected location changes',
    () async {
      final locationService = TestCanteenLocationService(
        repository: repository,
        initialLocation: CanteenLocations.fromId('mannheim_mensaria_metropol'),
      );
      final provider = CanteenProvider(
        repository,
        locationService,
        _FakeCanteenScraper(),
        DhbwAppCanteenSource(),
      );
      final monday = DateTime(2026, 2, 9);
      final weekStart = toStartOfWeek(monday);

      await insertLegacyMeal(
        Meal(
          date: weekStart,
          name: 'OldLocationMeal',
          category: 'Wahlessen 1',
          price: 3.5,
          notes: const <String>[],
          mealTypes: const <MealType>[],
        ),
      );

      final menus = await provider.getCachedWeek(monday);

      expect(menus.expand((menu) => menu.meals), isEmpty);
      expect(
        (await locationService.readSelection()).configuredId,
        'mannheim_mensaria_metropol',
      );
    },
  );
}

class _FakeCanteenScraper extends CanteenScraper {
  int loadWeekCalls = 0;
  Completer<void>? blocker;
  Future<void> Function(DateTime)? waitForWeek;

  @override
  Future<List<DailyMenu>> loadWeek(
    DateTime date, [
    CancellationToken? cancellationToken,
  ]) async {
    loadWeekCalls++;
    final pendingBlocker = blocker;
    if (pendingBlocker != null) {
      await pendingBlocker.future;
    }

    final weekStart = toStartOfWeek(date);
    await waitForWeek?.call(weekStart);
    final mondayMeal = Meal(
      date: weekStart,
      name: 'Meal_${weekStart.day}',
      category: 'Wahlessen 1',
      price: 3.5,
      notes: const <String>[],
      mealTypes: const [],
    );

    return <DailyMenu>[
      DailyMenu(date: weekStart, meals: <Meal>[mondayMeal]),
    ];
  }
}

class _FakeDhbwAppSource extends DhbwAppCanteenSource {
  final List<int> calls = <int>[];

  @override
  Future<List<DailyMenu>> loadWeek(
    String site,
    int mensaId,
    DateTime weekStart, [
    CancellationToken? cancellationToken,
  ]) async {
    calls.add(mensaId);

    return <DailyMenu>[
      DailyMenu(
        date: weekStart,
        meals: <Meal>[
          Meal(
            date: weekStart,
            name: 'DhbwAppMeal',
            category: 'main',
            price: 0,
            notes: const <String>[],
            mealTypes: const <MealType>[],
          ),
        ],
      ),
    ];
  }
}
