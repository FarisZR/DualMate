import 'package:dualmate/canteen/model/canteen_location.dart';
import 'package:dualmate/canteen/model/daily_menu.dart';
import 'package:dualmate/canteen/ui/viewmodels/canteen_view_model.dart';
import 'package:dualmate/common/appstart/performance_fixture_mode.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test_canteen_location_service.dart';
import '../canteen_ui_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'offline reload reads the changed location cache without network access',
    () async {
      final provider = _NetworkTrackingCanteenProvider();
      final locationService = TestCanteenLocationService(
        initialLocation: CanteenLocations.defaultLocation,
      );
      final model = CanteenViewModel(provider, locationService);
      addTearDown(model.dispose);

      await locationService.setSelectedLocation(CanteenLocations.supported[1]);
      await model.reloadSelectedLocation(allowNetworkRefresh: false);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(model.selectedLocation.id, CanteenLocations.supported[1].id);
      expect(provider.cachedWeekRequests, isNotEmpty);
      expect(provider.refreshWeekRequests, isEmpty);
      expect(provider.refreshWeekIfStaleRequests, isEmpty);
    },
  );

  test(
    'fixture-mode location event stays offline while reloading cached content',
    () async {
      if (!isPerformanceFixtureMode) return;

      final provider = _NetworkTrackingCanteenProvider();
      final locationService = TestCanteenLocationService(
        initialLocation: CanteenLocations.defaultLocation,
      );
      final model = CanteenViewModel(provider, locationService);
      addTearDown(model.dispose);

      model.initialize();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      provider.clearRequests();

      await locationService.setSelectedLocation(CanteenLocations.supported[1]);
      final deadline = DateTime.now().add(const Duration(seconds: 1));
      while (model.selectedLocation.id != CanteenLocations.supported[1].id &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(model.selectedLocation.id, CanteenLocations.supported[1].id);
      expect(provider.cachedWeekRequests, isNotEmpty);
      expect(provider.refreshWeekRequests, isEmpty);
      expect(provider.refreshWeekIfStaleRequests, isEmpty);
    },
  );
}

class _NetworkTrackingCanteenProvider extends TestCanteenProvider {
  final List<DateTime> cachedWeekRequests = [];
  final List<DateTime> refreshWeekRequests = [];
  final List<DateTime> refreshWeekIfStaleRequests = [];
  final Set<DateTime> _cachedWeeks = {};

  @override
  Future<List<DailyMenu>> getCachedWeek(DateTime date) async {
    final weekStart = toStartOfWeek(date);
    cachedWeekRequests.add(weekStart);
    if (_cachedWeeks.isEmpty) {
      _cachedWeeks.add(weekStart);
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
    refreshWeekRequests.add(toStartOfWeek(date));
    return mondayMealCanteenWeek(toStartOfWeek(date));
  }

  @override
  Future<List<DailyMenu>> refreshWeekIfStale(
    DateTime date, {
    Duration staleAfter = const Duration(hours: 2),
    CancellationToken? cancellationToken,
    bool prefetchNextWeek = true,
  }) async {
    refreshWeekIfStaleRequests.add(toStartOfWeek(date));
    return refreshWeek(date, cancellationToken);
  }

  void clearRequests() {
    cachedWeekRequests.clear();
    refreshWeekRequests.clear();
    refreshWeekIfStaleRequests.clear();
  }
}
