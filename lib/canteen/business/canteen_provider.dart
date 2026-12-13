import 'dart:async';

import 'package:dualmate/canteen/data/canteen_meal_repository.dart';
import 'package:dualmate/canteen/model/canteen_location.dart';
import 'package:dualmate/canteen/model/daily_menu.dart';
import 'package:dualmate/canteen/model/meal.dart';
import 'package:dualmate/canteen/business/canteen_location_service.dart';
import 'package:dualmate/canteen/service/canteen_scraper.dart';
import 'package:dualmate/canteen/service/dhbw_app_canteen_source.dart';
import 'package:dualmate/common/logging/performance_telemetry.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/date_utils.dart';

typedef CanteenMenuUpdatedCallback = Future<void> Function(
  List<DailyMenu> menus,
  DateTime start,
  DateTime end,
);

class CanteenProvider {
  static const _defaultFreshness = Duration(hours: 2);
  final CanteenMealRepository _repository;
  final CanteenLocationService _locationService;
  final CanteenScraper _scraper;
  final DhbwAppCanteenSource _dhbwAppSource;
  final List<CanteenMenuUpdatedCallback> _callbacks = [];
  final Map<({int revision, DateTime week}), Future<List<DailyMenu>>>
  _refreshInFlight = {};
  final Map<DateTime, DateTime> _lastRefreshAtByWeek = {};
  int? _freshnessRevision;

  CanteenProvider(
    this._repository,
    this._locationService,
    this._scraper,
    this._dhbwAppSource,
  );

  void addMenuUpdatedCallback(CanteenMenuUpdatedCallback callback) {
    _callbacks.add(callback);
  }

  void removeMenuUpdatedCallback(CanteenMenuUpdatedCallback callback) {
    _callbacks.remove(callback);
  }

  Future<List<DailyMenu>> getCachedWeek(DateTime date) async {
    final selection = await _locationService.readSelection();
    return _readCachedWeek(toStartOfWeek(date), selection.revision);
  }

  Future<List<DailyMenu>> _readCachedWeek(
    DateTime weekStart,
    int revision,
  ) async {
    final meals = await _repository.queryMealsBetween(
      weekStart,
      addDays(weekStart, 5),
      revision: revision,
    );
    return _groupMealsByDay(weekStart, meals);
  }

  Future<DateTime?> lastUpdatedForWeek(DateTime date) async {
    final selection = await _locationService.readSelection();
    final weekStart = toStartOfWeek(date);
    return _repository.latestMealDateBetween(
      weekStart,
      addDays(weekStart, 5),
      revision: selection.revision,
    );
  }

  Future<List<DailyMenu>> refreshWeek(
    DateTime date, [
    CancellationToken? cancellationToken,
  ]) {
    return refreshWeekIfStale(
      date,
      staleAfter: Duration.zero,
      cancellationToken: cancellationToken,
    );
  }

  Future<List<DailyMenu>> refreshWeekIfStale(
    DateTime date, {
    Duration staleAfter = _defaultFreshness,
    CancellationToken? cancellationToken,
    bool prefetchNextWeek = true,
  }) async {
    final selection = await _locationService.readSelection();
    final week = toStartOfWeek(date);
    if (_freshnessRevision != selection.revision) {
      _freshnessRevision = selection.revision;
      _lastRefreshAtByWeek.clear();
    }
    final cachedAt = _lastRefreshAtByWeek[week];
    final inFlight =
        _refreshInFlight[(revision: selection.revision, week: week)];
    if (inFlight == null &&
        cachedAt != null &&
        DateTime.now().difference(cachedAt) < staleAfter) {
      return _readCachedWeek(week, selection.revision);
    }

    final menus =
        await (inFlight ?? _refresh(selection, week, cancellationToken));
    if (prefetchNextWeek) {
      unawaited(_prefetch(selection, addDays(week, 7), cancellationToken));
    }
    return menus;
  }

  Future<List<DailyMenu>> _refresh(
    CanteenCacheSelection selection,
    DateTime week,
    CancellationToken? cancellationToken,
  ) async {
    final key = (revision: selection.revision, week: week);
    final existing = _refreshInFlight[key];
    if (existing != null) return existing;

    final refresh = _fetchAndStore(selection, week, cancellationToken);
    _refreshInFlight[key] = refresh;
    try {
      return await refresh;
    } finally {
      _refreshInFlight.remove(key);
    }
  }

  Future<List<DailyMenu>> _fetchAndStore(
    CanteenCacheSelection selection,
    DateTime week,
    CancellationToken? cancellationToken,
  ) async {
    final location = CanteenLocations.fromId(selection.configuredId);
    final weekEnd = addDays(week, 5);
    final menus = await _loadWeekForLocation(location, week, cancellationToken);
    final normalized = PerformanceTelemetry.instance.measureSync(
      'canteen.menu.parse',
      args: {'entryCount': menus.length, 'sourceType': 'unknown'},
      action: (task) {
        final result = _groupMealsByDay(
          week,
          menus.expand((menu) => menu.meals),
        );
        task.setData('loadedEntryCount', result.length);
        return result;
      },
    );
    cancellationToken?.throwIfCancelled();
    await _repository.replaceWeek(
      week,
      weekEnd,
      selection.revision,
      normalized.expand((menu) => menu.meals).toList(),
    );
    if ((await _locationService.readSelection()).revision !=
        selection.revision) {
      throw OperationCancelledException();
    }

    if (_freshnessRevision == selection.revision) {
      _lastRefreshAtByWeek[week] = DateTime.now();
    }
    for (final callback in List<CanteenMenuUpdatedCallback>.of(_callbacks)) {
      await callback(normalized, week, weekEnd);
    }
    return normalized;
  }

  Future<void> _prefetch(
    CanteenCacheSelection selection,
    DateTime week,
    CancellationToken? cancellationToken,
  ) async {
    final cachedAt = _lastRefreshAtByWeek[week];
    if (_freshnessRevision != selection.revision ||
        (cachedAt != null &&
            DateTime.now().difference(cachedAt) < _defaultFreshness)) {
      return;
    }
    try {
      await _refresh(selection, week, cancellationToken);
    } catch (_) {
      // The next week may be unavailable without affecting the requested week.
    }
  }

  Future<List<DailyMenu>> _loadWeekForLocation(
    CanteenLocation location,
    DateTime weekStart,
    CancellationToken? cancellationToken,
  ) {
    switch (location.source) {
      case CanteenLocationSource.karlsruheLegacy:
        return _scraper.loadWeek(weekStart, cancellationToken);
      case CanteenLocationSource.dhbwApp:
        final site = location.dhbwAppSite;
        final mensaId = location.dhbwAppMensaId;
        if (site == null || mensaId == null) {
          throw Exception('Missing DHBW.app id for selected canteen');
        }
        return _dhbwAppSource.loadWeek(
          site,
          mensaId,
          weekStart,
          cancellationToken,
        );
    }
  }

  /// Returns one menu per weekday of [weekStart], empty where no meal matches.
  List<DailyMenu> _groupMealsByDay(DateTime weekStart, Iterable<Meal> meals) {
    final mealsByDay = <DateTime, List<Meal>>{};
    for (final meal in meals) {
      mealsByDay.putIfAbsent(toStartOfDay(meal.date), () => []).add(meal);
    }

    return [
      for (var i = 0; i < 5; i++)
        DailyMenu(
          date: addDays(weekStart, i),
          meals: mealsByDay[addDays(weekStart, i)] ?? [],
        ),
    ];
  }
}
