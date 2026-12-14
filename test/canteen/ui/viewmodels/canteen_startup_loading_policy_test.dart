import 'dart:async';

import 'package:dualmate/canteen/model/daily_menu.dart';
import 'package:dualmate/canteen/ui/viewmodels/canteen_view_model.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test_canteen_location_service.dart';
import '../canteen_ui_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('prepare warms the current cache without a network refresh', () async {
    final weekStart = toStartOfWeek(DateTime.now());
    final provider = _TrackingCanteenProvider();
    final model = CanteenViewModel(provider, TestCanteenLocationService());
    addTearDown(model.dispose);

    await model.prepareForNavigation();

    expect(provider.cachedWeekRequests, <DateTime>[weekStart]);
    expect(provider.refreshWeekRequests, isEmpty);
    expect(provider.refreshWeekIfStaleRequests, isEmpty);
  });

  test('primeVisibleWeek loads only the requested week immediately', () async {
    final monday = DateTime(2026, 2, 9);
    final weekStart = toStartOfWeek(monday);
    final provider = _TrackingCanteenProvider();
    final model = CanteenViewModel(provider, TestCanteenLocationService());
    addTearDown(model.dispose);

    model.primeVisibleWeek(monday);
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(provider.cachedWeekRequests, <DateTime>[weekStart]);
    expect(provider.refreshWeekIfStaleRequests, <DateTime>[weekStart]);
  });

  test(
    'prefetchAdjacentWeeksDebounced refreshes next week for forward swipes',
    () async {
      final monday = DateTime(2026, 2, 9);
      final weekStart = toStartOfWeek(monday);
      final previous = toStartOfDay(
        weekStart.subtract(const Duration(days: 7)),
      );
      final next = toStartOfDay(weekStart.add(const Duration(days: 7)));
      final provider = _TrackingCanteenProvider();
      final model = CanteenViewModel(provider, TestCanteenLocationService());
      addTearDown(model.dispose);

      model.primeVisibleWeek(monday);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      provider.clearRequests();

      model.prefetchAdjacentWeeksDebounced(monday);
      model.prefetchAdjacentWeeksDebounced(monday);
      await Future<void>.delayed(const Duration(milliseconds: 320));

      expect(provider.cachedWeekRequests.toSet(), <DateTime>{previous, next});
      expect(provider.refreshWeekIfStaleRequests, <DateTime>[next]);
      expect(model.visibleContentDays, <DateTime>[weekStart, next]);
    },
  );

  test(
    'refreshVisibleWeekIfStale throttles repeated same-week requests',
    () async {
      final monday = DateTime(2026, 2, 9);
      final weekStart = toStartOfWeek(monday);
      final provider = _TrackingCanteenProvider();
      final model = CanteenViewModel(provider, TestCanteenLocationService());
      addTearDown(model.dispose);

      model.primeVisibleWeek(monday);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      provider.clearRequests();

      model.refreshVisibleWeekIfStale(monday, staleAfter: Duration.zero);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      model.refreshVisibleWeekIfStale(monday);
      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(provider.refreshWeekIfStaleRequests, <DateTime>[weekStart]);
    },
  );

  test('loadWeek clears loading state when request becomes stale', () async {
    final monday = DateTime(2026, 2, 9);
    final weekStart = toStartOfWeek(monday);
    final provider = _TrackingCanteenProvider(blockCachedWeek: true);
    final model = CanteenViewModel(provider, TestCanteenLocationService());

    final load = model.loadWeek(weekStart, allowNetworkRefresh: false);
    await provider.cachedWeekRequestStarted.future;
    expect(model.isLoadingWeek(weekStart), isTrue);

    model.dispose();
    provider.releaseCachedWeekRequest();
    await load;

    expect(model.isLoadingWeek(weekStart), isFalse);
  });
}

class _TrackingCanteenProvider extends TestCanteenProvider {
  final List<DateTime> cachedWeekRequests = [];
  final List<DateTime> refreshWeekRequests = [];
  final List<DateTime> refreshWeekIfStaleRequests = [];
  final Set<DateTime> _cachedWeeks = <DateTime>{};
  final bool blockCachedWeek;
  final Completer<void> cachedWeekRequestStarted = Completer<void>();
  final Completer<void> _releaseCachedWeekRequest = Completer<void>();

  _TrackingCanteenProvider({this.blockCachedWeek = false});

  DateTime get _baseWeekStart => toStartOfWeek(DateTime(2026, 2, 9));

  @override
  Future<List<DailyMenu>> getCachedWeek(DateTime date) async {
    final weekStart = toStartOfWeek(date);
    cachedWeekRequests.add(weekStart);
    if (blockCachedWeek) {
      if (!cachedWeekRequestStarted.isCompleted) {
        cachedWeekRequestStarted.complete();
      }
      await _releaseCachedWeekRequest.future;
    }

    // Simulate cold startup: only the current week exists in local cache.
    if (_cachedWeeks.isEmpty) {
      _cachedWeeks.add(_baseWeekStart);
    }
    if (!_cachedWeeks.contains(weekStart)) {
      return emptyCanteenWeek(weekStart);
    }
    return mondayMealCanteenWeek(weekStart);
  }

  @override
  Future<List<DailyMenu>> refreshWeek(
    DateTime date, [
    CancellationToken? cancellationToken,
  ]) async {
    final weekStart = toStartOfWeek(date);
    refreshWeekRequests.add(weekStart);
    _cachedWeeks.add(weekStart);
    final menus = mondayMealCanteenWeek(weekStart);
    await notifyMenuUpdated(menus, weekStart);
    return menus;
  }

  void clearRequests() {
    cachedWeekRequests.clear();
    refreshWeekRequests.clear();
    refreshWeekIfStaleRequests.clear();
  }

  void releaseCachedWeekRequest() {
    if (_releaseCachedWeekRequest.isCompleted) {
      return;
    }
    _releaseCachedWeekRequest.complete();
  }

  @override
  Future<List<DailyMenu>> refreshWeekIfStale(
    DateTime date, {
    Duration staleAfter = const Duration(hours: 2),
    CancellationToken? cancellationToken,
    bool prefetchNextWeek = true,
  }) async {
    final weekStart = toStartOfWeek(date);
    refreshWeekIfStaleRequests.add(weekStart);
    return refreshWeek(date, cancellationToken);
  }
}
