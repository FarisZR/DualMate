import 'dart:async';

import 'package:dualmate/canteen/business/canteen_provider.dart';
import 'package:dualmate/canteen/data/canteen_meal_repository.dart';
import 'package:dualmate/canteen/model/canteen_filter.dart';
import 'package:dualmate/canteen/model/daily_menu.dart';
import 'package:dualmate/canteen/model/meal.dart';
import 'package:dualmate/canteen/service/canteen_scraper.dart';
import 'package:dualmate/canteen/service/dhbw_app_canteen_source.dart';
import 'package:dualmate/canteen/ui/canteen_page.dart';
import 'package:dualmate/canteen/ui/canteen_page_sync_coordinator.dart';
import 'package:dualmate/canteen/ui/viewmodels/canteen_view_model.dart';
import 'package:dualmate/common/data/database_access.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/expressive_loading_indicator.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../test_canteen_location_service.dart';

final _testToday = DateTime(2026, 10, 20);

CanteenViewModel _createViewModel(
  _FakeCanteenProvider provider, {
  DateTime? today,
}) => CanteenViewModel(
  provider,
  TestCanteenLocationService(),
  now: () => today ?? _testToday,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (anchor, first, next) in [
    (DateTime(2026, 3, 27), DateTime(2026, 3, 27), DateTime(2026, 3, 30)),
    (DateTime(2026, 3, 28), DateTime(2026, 3, 30), DateTime(2026, 3, 31)),
    (DateTime(2026, 3, 29), DateTime(2026, 3, 30), DateTime(2026, 3, 31)),
    (DateTime(2026, 10, 23), DateTime(2026, 10, 23), DateTime(2026, 10, 26)),
    (DateTime(2026, 10, 24), DateTime(2026, 10, 26), DateTime(2026, 10, 27)),
    (DateTime(2026, 10, 25), DateTime(2026, 10, 26), DateTime(2026, 10, 27)),
  ]) {
    testWidgets('opens and pages through weekday menus from $anchor', (
      tester,
    ) async {
      final firstWeek = toStartOfDay(toMonday(first));
      final nextWeek = toStartOfDay(toMonday(next));
      final provider = _FakeCanteenProvider({
        firstWeek: _buildWeekMenusWithMealDays(firstWeek, {first, next}),
        if (nextWeek != firstWeek)
          nextWeek: _buildWeekMenusWithSingleDayMeal(nextWeek, next),
      });
      final model = _createViewModel(provider, today: anchor);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        model.dispose();
      });
      await model.loadWeek(firstWeek, allowNetworkRefresh: false);
      if (nextWeek != firstWeek) {
        await model.loadWeek(nextWeek, allowNetworkRefresh: false);
      }
      await tester.pumpWidget(_wrapWithApp(model));
      await _pumpFor(tester, const Duration(milliseconds: 900));
      final viewport = tester.getRect(find.byType(PageView));
      expect(_hasVisibleText(tester, _mealNameFor(first), viewport), isTrue);
      await tester.fling(find.byType(PageView), const Offset(-600, 0), 1400);
      await _pumpFor(tester, const Duration(milliseconds: 600));
      expect(_hasVisibleText(tester, _mealNameFor(next), viewport), isTrue);
      expect(_hasVisibleText(tester, _mealNameFor(first), viewport), isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'a slow refresh leaves the current meal or filter message in place',
    (tester) async {
      final day = _testToday;
      final week = toStartOfDay(toMonday(day));
      final gate = Completer<void>();
      final provider = _FakeCanteenProvider({
        week: _buildWeekMenusWithSingleDayMeal(week, day),
      }, networkGate: gate);
      final model = _createViewModel(provider);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        model.dispose();
      });
      await tester.pumpWidget(_wrapWithApp(model));
      await _pumpFor(tester, const Duration(milliseconds: 900));
      expect(find.text(_mealNameFor(day)), findsOneWidget);
      model.setFilter(CanteenFilter.vegan);
      await tester.pump();
      expect(find.text('No meals match this filter today'), findsOneWidget);
      gate.complete();
      await tester.pump();
      expect(find.text('No meals match this filter today'), findsOneWidget);
      expect(find.text(_mealNameFor(day)), findsNothing);
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'the location picker only applies a new canteen on confirmation',
    (tester) async {
      final model = _createViewModel(_FakeCanteenProvider({}));
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        model.dispose();
      });
      await tester.pumpWidget(_wrapWithApp(model));
      await _pumpFor(tester, const Duration(milliseconds: 900));
      final location = model.selectedLocation;
      await tester.tap(find.byTooltip('Select canteen'));
      await tester.pumpAndSettle();
      final stuttgart = find.text('DHBW Stuttgart');
      await tester.ensureVisible(stuttgart);
      await tester.pumpAndSettle();
      await tester.tap(stuttgart);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(model.selectedLocation, location);
      await tester.tap(find.byTooltip('Select canteen'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(stuttgart);
      await tester.pumpAndSettle();
      await tester.tap(stuttgart);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ok'));
      await _pumpFor(tester, const Duration(milliseconds: 900));
      expect(model.selectedLocation.name, 'DHBW Stuttgart');
      expect(find.textContaining('Mensa Central'), findsOneWidget);
    },
  );

  testWidgets(
    'dietary filter chips toggle on and off without an All chip',
    (tester) async {
      tester.view.physicalSize = const Size(411, 914);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final model = _createViewModel(_FakeCanteenProvider({}));
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        model.dispose();
      });
      await tester.pumpWidget(_wrapWithApp(model));
      await _pumpFor(tester, const Duration(milliseconds: 900));
      final chips = find.byType(FilterChip);
      expect(chips, findsNWidgets(CanteenFilter.values.length - 1));
      expect(find.widgetWithText(FilterChip, 'All'), findsNothing);
      await tester.ensureVisible(chips.last);
      await tester.pumpAndSettle();
      expect(tester.getRect(chips.last).right, lessThanOrEqualTo(411));
      await tester.tap(chips.last);
      await tester.pumpAndSettle();
      expect(model.filter, CanteenFilter.vegan);
      await tester.tap(find.widgetWithText(FilterChip, 'Vegetarian'));
      await tester.pumpAndSettle();
      expect(model.filter, CanteenFilter.vegetarian);
      await tester.tap(find.widgetWithText(FilterChip, 'Vegetarian'));
      await tester.pumpAndSettle();
      expect(model.filter, CanteenFilter.all);
    },
  );

  testWidgets('a filter that hides every meal offers to show all meals', (
    tester,
  ) async {
    final weekStart = toStartOfDay(toMonday(_testToday));
    final provider = _FakeCanteenProvider({
      weekStart: _buildWeekMenusWithMealDays(weekStart, {_testToday}),
    });
    final model = _createViewModel(provider);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      model.dispose();
    });
    await model.loadWeek(weekStart, allowNetworkRefresh: false);
    await tester.pumpWidget(_wrapWithApp(model));
    await _pumpFor(tester, const Duration(milliseconds: 900));
    expect(find.text(_mealNameFor(_testToday)), findsOneWidget);

    await tester.tap(find.widgetWithText(FilterChip, 'Vegan'));
    expect(model.filter, CanteenFilter.vegan);
    await _pumpFor(tester, const Duration(milliseconds: 600));

    expect(find.text('No meals match this filter today'), findsOneWidget);
    expect(find.text('No menu available for this day'), findsNothing);

    await tester.tap(find.text('Show all meals'));
    await _pumpFor(tester, const Duration(milliseconds: 600));

    expect(model.filter, CanteenFilter.all);
    expect(find.text(_mealNameFor(_testToday)), findsOneWidget);
  });

  for (final locale in ['en', 'de']) {
    testWidgets(
      'date navigation keeps today selected when an earlier menu arrives ($locale)',
      (tester) async {
        final today = _testToday;
        final week = toStartOfDay(toMonday(today));
        final earlier = addDays(week, -7);
        final menus = {week: _buildWeekMenusWithSingleDayMeal(week, today)};
        final provider = _FakeCanteenProvider(menus);
        final model = _createViewModel(provider);
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox());
          model.dispose();
        });
        await tester.pumpWidget(_wrapWithApp(model, locale: Locale(locale)));
        await _pumpFor(tester, const Duration(milliseconds: 900));
        final viewport = tester.getRect(find.byType(PageView));
        final earlierChip = find.byKey(
          ValueKey<String>('canteen_day_chip_${earlier.toIso8601String()}'),
        );
        final todayChip = find.byKey(
          ValueKey<String>('canteen_day_chip_${today.toIso8601String()}'),
        );
        expect(earlierChip, findsNothing);
        expect(todayChip, findsOneWidget);
        menus[earlier] = _buildWeekMenusWithSingleDayMeal(earlier, earlier);
        await provider.refreshWeek(earlier);
        await tester.pumpAndSettle();
        expect(_hasVisibleText(tester, _mealNameFor(today), viewport), isTrue);
        await tester.tap(earlierChip);
        await tester.pumpAndSettle();
        expect(
          _hasVisibleText(tester, _mealNameFor(earlier), viewport),
          isTrue,
        );
        await tester.tap(todayChip);
        await tester.pumpAndSettle();
        expect(_hasVisibleText(tester, _mealNameFor(today), viewport), isTrue);
        await tester.tap(earlierChip);
        await tester.pumpAndSettle();
        expect(
          _hasVisibleText(tester, _mealNameFor(earlier), viewport),
          isTrue,
        );
        menus[earlier] = _buildWeekMenusWithMealDays(earlier, {});
        await provider.refreshWeek(earlier);
        await tester.pumpAndSettle();
        expect(_hasVisibleText(tester, _mealNameFor(today), viewport), isTrue);
      },
    );
  }

  testWidgets(
    'today stays visible at large type when the previous week arrives',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final week = toMonday(_testToday);
      final earlier = addDays(week, -7);
      final menus = {week: _buildWeekMenusWithSingleDayMeal(week, _testToday)};
      final provider = _FakeCanteenProvider(menus);
      final model = _createViewModel(provider);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        model.dispose();
      });
      await tester.pumpWidget(_wrapWithApp(model, locale: const Locale('de')));
      await _pumpFor(tester, const Duration(milliseconds: 900));
      final chip = find.byKey(
        ValueKey('canteen_day_chip_${_testToday.toIso8601String()}'),
      );
      expect(chip.hitTestable(), findsOneWidget);
      menus[earlier] = _buildWeekMenusWithMealDays(earlier, {
        for (var i = 0; i < 5; i++) addDays(earlier, i),
      });
      await provider.refreshWeek(earlier);
      await tester.pumpAndSettle();
      expect(chip.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('quick repeated day taps land on the tapped day', (tester) async {
    final today = _testToday;
    final week = toStartOfDay(toMonday(today));
    final provider = _FakeCanteenProvider({
      week: _buildWeekMenusWithMealDays(week, {
        for (var i = 0; i < 5; i++) addDays(week, i),
      }),
    });
    final model = _createViewModel(provider);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      model.dispose();
    });
    await tester.pumpWidget(_wrapWithApp(model));
    await _pumpFor(tester, const Duration(milliseconds: 900));
    final viewport = tester.getRect(find.byType(PageView));
    Finder chipFor(DateTime d) => find.byKey(
      ValueKey<String>('canteen_day_chip_${toStartOfDay(d).toIso8601String()}'),
    );

    await tester.tap(chipFor(addDays(today, 1)));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(chipFor(addDays(today, 2)));
    await tester.pumpAndSettle();
    expect(
      _hasVisibleText(tester, _mealNameFor(addDays(today, 2)), viewport),
      isTrue,
    );

    await tester.tap(chipFor(addDays(today, 1)));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(chipFor(addDays(today, -1)));
    await tester.pumpAndSettle();
    expect(
      _hasVisibleText(tester, _mealNameFor(addDays(today, -1)), viewport),
      isTrue,
    );
  });

  testWidgets('limits page count to only days with content', (tester) async {
    final today = _testToday;
    final weekStart = toStartOfDay(toMonday(today));
    final menus = _buildWeekMenusWithSingleDayMeal(weekStart, today);

    final provider = _FakeCanteenProvider({weekStart: menus});
    final viewModel = _createViewModel(provider);
    addTearDown(viewModel.dispose);
    await viewModel.loadWeek(weekStart);

    await tester.pumpWidget(_wrapWithApp(viewModel));
    await _pumpFor(tester, const Duration(milliseconds: 700));

    final pageView = tester.widget<PageView>(find.byType(PageView));
    final delegate = pageView.childrenDelegate as SliverChildBuilderDelegate;
    expect(delegate.childCount, 1);
  });

  testWidgets('shows horizontal stretching overscroll indicator', (
    tester,
  ) async {
    final today = _testToday;
    final weekStart = toStartOfDay(toMonday(today));
    final menus = _buildWeekMenusWithSingleDayMeal(weekStart, today);

    final provider = _FakeCanteenProvider({weekStart: menus});
    final viewModel = _createViewModel(provider);
    addTearDown(viewModel.dispose);
    await viewModel.loadWeek(weekStart);

    await tester.pumpWidget(_wrapWithApp(viewModel));
    await _pumpFor(tester, const Duration(milliseconds: 700));

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is StretchingOverscrollIndicator &&
            widget.axisDirection == AxisDirection.right,
      ),
      findsWidgets,
    );
  });

  testWidgets('prebuilds adjacent canteen pages before first swipe', (
    tester,
  ) async {
    final today = _testToday;
    final weekStart = toStartOfDay(toMonday(today));
    final menus = _buildWeekMenusWithSingleDayMeal(weekStart, today);

    final provider = _FakeCanteenProvider({weekStart: menus});
    final viewModel = _createViewModel(provider);
    addTearDown(viewModel.dispose);
    await viewModel.loadWeek(weekStart);

    await tester.pumpWidget(_wrapWithApp(viewModel));
    await _pumpFor(tester, const Duration(milliseconds: 700));

    final pageView = tester.widget<PageView>(find.byType(PageView));
    expect(pageView.allowImplicitScrolling, isTrue);
  });

  testWidgets('does not allow paging to empty days before/after content', (
    tester,
  ) async {
    final today = _testToday;
    final weekStart = toStartOfDay(toMonday(today));
    final menus = _buildWeekMenusWithSingleDayMeal(weekStart, today);

    final provider = _FakeCanteenProvider({weekStart: menus});
    final viewModel = _createViewModel(provider);
    addTearDown(viewModel.dispose);
    await viewModel.loadWeek(weekStart);

    await tester.pumpWidget(_wrapWithApp(viewModel));
    await _pumpFor(tester, const Duration(milliseconds: 700));

    expect(find.text(_mealNameFor(today)), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-400, 0));
    await _pumpFor(tester, const Duration(milliseconds: 600));
    expect(find.text(_mealNameFor(today)), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(400, 0));
    await _pumpFor(tester, const Duration(milliseconds: 600));
    expect(find.text(_mealNameFor(today)), findsOneWidget);
  });

  testWidgets('preloads next week before the first swipe', (tester) async {
    final today = _testToday;
    final weekStart = toStartOfDay(toMonday(today));
    final nextWeekStart = addDays(weekStart, 7);
    final menusByWeek = <DateTime, List<DailyMenu>>{
      weekStart: _buildWeekMenusWithSingleDayMeal(weekStart, today),
      nextWeekStart: _buildWeekMenusWithSingleDayMeal(
        nextWeekStart,
        nextWeekStart,
      ),
    };

    final provider = _FakeCanteenProvider(
      menusByWeek,
      cacheOnlyKnownWeeks: true,
    );
    final viewModel = _createViewModel(provider);
    addTearDown(viewModel.dispose);
    await viewModel.loadWeek(weekStart);

    await tester.pumpWidget(_wrapWithApp(viewModel));
    await _pumpFor(tester, const Duration(milliseconds: 900));

    final pageView = tester.widget<PageView>(find.byType(PageView));
    final delegate = pageView.childrenDelegate as SliverChildBuilderDelegate;
    expect(delegate.childCount, 2);
  });

  testWidgets('keeps the pager mounted while loading becomes content', (
    tester,
  ) async {
    final today = _testToday;
    final weekStart = toStartOfDay(toMonday(today));
    final cacheGate = Completer<void>();
    final provider = _FakeCanteenProvider({
      weekStart: _buildWeekMenusWithSingleDayMeal(weekStart, today),
    }, cacheGate: cacheGate);
    final viewModel = _createViewModel(provider);
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_wrapWithApp(viewModel));
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pump();

    final pageViewFinder = find.byKey(
      const ValueKey<String>('canteen_page_view'),
    );
    final pageViewElement = tester.element(pageViewFinder);
    expect(find.byType(ExpressiveLoadingIndicator), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('canteen_page_view')),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate((widget) {
        final key = widget.key;
        return key is ValueKey<String> &&
            key.value.startsWith('canteen_state_loading_');
      }),
      findsWidgets,
    );

    cacheGate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));

    expect(tester.element(pageViewFinder), same(pageViewElement));
    expect(
      find
          .descendant(of: pageViewFinder, matching: find.byType(Scrollable))
          .evaluate()
          .length,
      2,
    );
    expect(
      find.byWidgetPredicate((widget) {
        final key = widget.key;
        return key is ValueKey<String> &&
            key.value.startsWith('canteen_state_loading_');
      }),
      findsWidgets,
    );
    expect(
      find.byWidgetPredicate((widget) {
        final key = widget.key;
        return key is ValueKey<String> &&
            key.value.startsWith('canteen_state_ready_');
      }),
      findsWidgets,
    );
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.text(_mealNameFor(today)), findsOneWidget);
  });

  testWidgets('does not keep the previous day content after a pager swipe', (
    tester,
  ) async {
    final today = _testToday;
    final tomorrow = addDays(today, 1);
    final weekStart = toStartOfDay(toMonday(today));
    final provider = _FakeCanteenProvider({
      weekStart: _buildWeekMenusWithMealDays(weekStart, {today, tomorrow}),
    });
    final viewModel = _createViewModel(provider);
    addTearDown(viewModel.dispose);
    await viewModel.loadWeek(weekStart, allowNetworkRefresh: false);

    await tester.pumpWidget(_wrapWithApp(viewModel));
    await _pumpFor(tester, const Duration(milliseconds: 700));
    final pageRect = tester.getRect(
      find.byKey(const ValueKey<String>('canteen_page_view')),
    );
    expect(_hasVisibleText(tester, _mealNameFor(today), pageRect), isTrue);

    await tester.fling(find.byType(PageView), const Offset(-600, 0), 1400);
    await _pumpFor(tester, const Duration(milliseconds: 600));

    expect(_hasVisibleText(tester, _mealNameFor(tomorrow), pageRect), isTrue);
    expect(_hasVisibleText(tester, _mealNameFor(today), pageRect), isFalse);
  });

  test('defers page sync while pager is transitioning or scrolling', () {
    expect(
      shouldDeferCanteenPageSync(
        hasClients: false,
        attachedPositions: 0,
        isScrolling: false,
        hasPendingPageDelta: false,
      ),
      isTrue,
    );
    expect(
      shouldDeferCanteenPageSync(
        hasClients: true,
        attachedPositions: 2,
        isScrolling: false,
        hasPendingPageDelta: false,
      ),
      isTrue,
    );
    expect(
      shouldDeferCanteenPageSync(
        hasClients: true,
        attachedPositions: 1,
        isScrolling: true,
        hasPendingPageDelta: false,
      ),
      isTrue,
    );
    expect(
      shouldDeferCanteenPageSync(
        hasClients: true,
        attachedPositions: 1,
        isScrolling: false,
        hasPendingPageDelta: true,
      ),
      isTrue,
    );
    expect(
      shouldDeferCanteenPageSync(
        hasClients: true,
        attachedPositions: 1,
        isScrolling: false,
        hasPendingPageDelta: false,
      ),
      isFalse,
    );
  });

  test('treats an uncommitted page move as pending', () {
    expect(
      hasPendingCommittedCanteenPage(committedPage: 0, currentPage: null),
      isFalse,
    );
    expect(
      hasPendingCommittedCanteenPage(committedPage: 0, currentPage: 0.2),
      isTrue,
    );
    expect(
      hasPendingCommittedCanteenPage(committedPage: 0, currentPage: 0.6),
      isTrue,
    );
    expect(
      hasPendingCommittedCanteenPage(committedPage: 1, currentPage: 1.0),
      isFalse,
    );
  });

  test('preserves the selected date even when the pager indices change', () {
    final monday = DateTime(2026, 2, 9);
    final tuesday = monday.add(const Duration(days: 1));
    final wednesday = monday.add(const Duration(days: 2));

    expect(
      resolveCanteenPageSyncTarget(
        baseDate: monday,
        visibleDays: <DateTime>[monday, tuesday],
        selectedDate: null,
        currentPage: 1,
      ),
      tuesday,
    );

    expect(
      resolveCanteenPageSyncTarget(
        baseDate: monday,
        visibleDays: <DateTime>[monday, tuesday],
        selectedDate: monday,
        currentPage: 1,
      ),
      monday,
    );

    expect(
      resolveCanteenPageSyncTarget(
        baseDate: monday,
        visibleDays: <DateTime>[monday, tuesday, wednesday],
        selectedDate: wednesday,
        currentPage: 0,
      ),
      wednesday,
    );
  });

  test('gives each canteen day a stable key', () {
    final monday = DateTime(2026, 2, 9);
    final tuesday = monday.add(const Duration(days: 1));
    expect(canteenDayViewKey(monday), isNot(canteenDayViewKey(tuesday)));
    expect(
      canteenDayViewKey(monday),
      canteenDayViewKey(DateTime(2026, 2, 9, 15, 30)),
    );
  });

  test(
    'keeps the page-content mode key stable from loading through paging',
    () {
      final monday = DateTime(2026, 2, 9);
      final tuesday = monday.add(const Duration(days: 1));

      expect(
        canteenPageContentModeKey(const <DateTime>[]),
        'canteen_page_content',
      );
      expect(
        canteenPageContentModeKey(<DateTime>[monday]),
        'canteen_page_content',
      );
      expect(
        canteenPageContentModeKey(<DateTime>[monday, tuesday]),
        'canteen_page_content',
      );
    },
  );

  test('finds a canteen day index from its stable key', () {
    final monday = DateTime(2026, 2, 9);
    final tuesday = monday.add(const Duration(days: 1));
    final wednesday = monday.add(const Duration(days: 2));
    final days = <DateTime>[monday, tuesday, wednesday];

    expect(findCanteenDayIndexByKey(canteenDayViewKey(monday), days), 0);
    expect(findCanteenDayIndexByKey(canteenDayViewKey(tuesday), days), 1);
    expect(
      findCanteenDayIndexByKey(const ValueKey<String>('unknown'), days),
      isNull,
    );
  });
}

Future<void> _pumpFor(WidgetTester tester, Duration total) async {
  const step = Duration(milliseconds: 16);
  final iterations = (total.inMilliseconds / step.inMilliseconds).ceil();
  for (var i = 0; i < iterations; i++) {
    await tester.pump(step);
  }
}

bool _hasVisibleText(WidgetTester tester, String text, Rect viewport) {
  for (final element in find.text(text).evaluate()) {
    final renderObject = element.renderObject;
    if (renderObject is! RenderBox || !renderObject.hasSize) continue;
    final rect = renderObject.localToGlobal(Offset.zero) & renderObject.size;
    if (!rect.intersect(viewport).isEmpty) return true;
  }
  return false;
}

Widget _wrapWithApp(
  CanteenViewModel viewModel, {
  Locale locale = const Locale('en'),
}) {
  return ChangeNotifierProvider<CanteenViewModel>.value(
    value: viewModel,
    child: MaterialApp(
      locale: locale,
      localizationsDelegates: const [
        LocalizationDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('en'), Locale('de')],
      home: Scaffold(body: CanteenPage()),
    ),
  );
}

List<DailyMenu> _buildWeekMenusWithSingleDayMeal(
  DateTime weekStart,
  DateTime mealDay,
) {
  return _buildWeekMenusWithMealDays(weekStart, {mealDay});
}

List<DailyMenu> _buildWeekMenusWithMealDays(
  DateTime weekStart,
  Set<DateTime> mealDays,
) {
  final normalizedMealDays = mealDays.map(toStartOfDay).toSet();
  final dailyMenus = <DailyMenu>[];

  for (var i = 0; i < 5; i++) {
    final day = addDays(weekStart, i);
    dailyMenus.add(
      DailyMenu(
        date: day,
        meals: normalizedMealDays.contains(day) ? [_mealForDay(day)] : <Meal>[],
      ),
    );
  }

  return dailyMenus;
}

Meal _mealForDay(DateTime day) {
  return Meal(
    date: day,
    name: _mealNameFor(day),
    category: 'Wahlessen 1',
    price: 3.9,
    notes: const <String>[],
    mealTypes: const [],
  );
}

String _mealNameFor(DateTime day) {
  return 'Meal_${day.year}_${day.month}_${day.day}';
}

class _FakeCanteenProvider extends CanteenProvider {
  final Map<DateTime, List<DailyMenu>> _menusByWeek;
  final List<CanteenMenuUpdatedCallback> _callbacks = [];
  final bool cacheOnlyKnownWeeks;
  final Completer<void>? cacheGate;
  final Completer<void>? networkGate;
  final Set<DateTime> _cachedWeeks = <DateTime>{};

  _FakeCanteenProvider(
    this._menusByWeek, {
    this.cacheOnlyKnownWeeks = false,
    this.cacheGate,
    this.networkGate,
  }) : super(
         CanteenMealRepository(_FakeDatabaseAccess()),
         TestCanteenLocationService(),
         CanteenScraper(),
         DhbwAppCanteenSource(),
       );

  @override
  void addMenuUpdatedCallback(CanteenMenuUpdatedCallback callback) {
    _callbacks.add(callback);
  }

  @override
  void removeMenuUpdatedCallback(CanteenMenuUpdatedCallback callback) {
    _callbacks.remove(callback);
  }

  @override
  Future<List<DailyMenu>> getCachedWeek(DateTime date) async {
    await cacheGate?.future;
    final weekStart = toStartOfDay(toMonday(date));
    if (cacheOnlyKnownWeeks && !_cachedWeeks.contains(weekStart)) {
      return _emptyWeek(weekStart);
    }
    return _menusForWeek(date);
  }

  @override
  Future<DateTime?> lastUpdatedForWeek(DateTime date) async {
    return null;
  }

  @override
  Future<List<DailyMenu>> refreshWeek(
    DateTime date, [
    CancellationToken? cancellationToken,
  ]) async {
    final weekStart = toStartOfDay(toMonday(date));
    await networkGate?.future;
    final weekEnd = addDays(weekStart, 5);
    final menus = _menusForWeek(date);
    _cachedWeeks.add(weekStart);

    for (final callback in _callbacks) {
      await callback(menus, weekStart, weekEnd);
    }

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
    final weekStart = toStartOfDay(toMonday(date));
    return _menusByWeek[weekStart] ?? _emptyWeek(weekStart);
  }

  List<DailyMenu> _emptyWeek(DateTime weekStart) {
    return List.generate(5, (index) {
      final date = addDays(weekStart, index);
      return DailyMenu(date: date, meals: <Meal>[]);
    });
  }
}

class _FakeDatabaseAccess extends DatabaseAccess {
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
  }) async {
    return <Map<String, dynamic>>[];
  }

  @override
  Future<List<Map<String, dynamic>>> rawQuery(
    String sql,
    List<dynamic> parameters,
  ) async {
    return <Map<String, dynamic>>[];
  }

  @override
  Future<int> deleteWhere(
    String table, {
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    return 0;
  }
}
