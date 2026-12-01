import 'dart:async';
import 'dart:math';

import 'package:dualmate/common/logging/app_diagnostics.dart';
import 'package:dualmate/common/logging/crash_reporting.dart';
import 'package:dualmate/common/logging/diagnostic_exception_filter.dart';
import 'package:dualmate/common/ui/viewmodels/base_view_model.dart';
import 'package:dualmate/common/logging/performance_telemetry.dart';
import 'package:dualmate/common/util/cancelable_mutex.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:dualmate/schedule/ui/viewmodels/schedule_freshness_gate.dart';
import 'package:dualmate/schedule/ui/viewmodels/schedule_update_request_gate.dart';
import 'package:dualmate/schedule/ui/viewmodels/visible_weekly_schedule_snapshot.dart';
import 'package:dualmate/common/util/widget_navigation_payload.dart';
import 'package:flutter/foundation.dart';

void _debugScheduleError(String message, Object error, StackTrace trace) {
  if (kDebugMode) {
    debugPrint('$message: $error');
    debugPrint('$trace');
  }
}

class WeeklyScheduleViewModel extends BaseViewModel {
  static const visibleWeekNoticeProperty = 'visibleWeekNotice';
  static const Duration weekDuration = Duration(days: 7);
  static const Duration _initialRefreshDelay = Duration(seconds: 8);
  static const Duration _visibleInitialRefreshDelay = Duration(
    milliseconds: 80,
  );
  static const Duration _visibleRefreshDebounceDelay = Duration(
    milliseconds: 2500,
  );
  static const int _maxRetainedWeeks = 12;

  final ScheduleProvider scheduleProvider;
  final ScheduleSourceProvider scheduleSourceProvider;
  final DateTime Function() _nowProvider;

  late DateTime currentDateStart;
  late DateTime currentDateEnd;

  bool _hasCurrentDateRange = false;

  /// Set once the student picks a week (pager, arrows, Current week, widget).
  /// From then on only the committed week may drive the visible state, so
  /// deferred startup work cannot pull the header away from the grid.
  bool _hasUserSelectedWeek = false;

  /// The week [weekSchedule] belongs to. It can briefly lag behind
  /// [currentDateStart] while the committed week's cache read is in flight.
  DateTime? _weekScheduleStart;
  DateTime? _weekScheduleEnd;

  DateTime? clippedDateStart;
  DateTime? clippedDateEnd;

  bool didUpdateScheduleIntoFuture = true;

  int displayStartHour = 7;
  int displayEndHour = 17;

  void Function(DateTime weekStart, String? browserUrl)? _queryFailedCallback;

  bool updateFailed = false;
  bool initializeFailed = false;

  _VisibleWeekNotice? _visibleWeekNotice;

  bool get visibleWeekLoadFailed =>
      _visibleWeekNotice == _VisibleWeekNotice.loadFailed;
  bool get visibleWeekIncomplete =>
      _visibleWeekNotice == _VisibleWeekNotice.incomplete;

  static const List<Duration> _visibleRetryDelays = <Duration>[
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 15),
    Duration(seconds: 30),
  ];
  Timer? _visibleRetryTimer;
  int _visibleRetryAttempt = 0;
  int _visibleOutcomeSequence = 0;
  bool _isScheduleVisible = true;
  bool _needsVisibleRetry = false;
  bool _isInForeground = true;
  bool _queryFailureAnnounced = false;

  bool isUpdating = false;
  final ScheduleUpdateRequestGate _updateRequestGate =
      ScheduleUpdateRequestGate(minInterval: const Duration(seconds: 1));
  final ScheduleFreshnessGate _entryRefreshGate = ScheduleFreshnessGate(
    staleAfter: const Duration(minutes: 20),
  );
  Schedule? weekSchedule;
  final Map<String, ScheduleFreshnessGate> _windowFreshnessGates = {};
  final Set<String> _knownFetchedWindows = <String>{};
  final Map<String, Schedule> _memoryWeekCache = {};
  final Map<String, Future<void>> _prefetchInFlight = {};
  final Map<
    String,
    ({CancellationToken token, Future<ScheduleQueryResult?> future})
  >
  _refreshInFlightByWindow = {};
  int _scheduleSourceGeneration = 0;
  Timer? _windowRefreshTimer;

  VisibleWeeklyScheduleSnapshot? _visibleScheduleSnapshot;
  int _visibleScheduleVersion = 0;
  bool _isVisiblePaging = false;
  _QueuedVisibleScheduleResult? _queuedVisibleScheduleResult;
  int _visibleStateRequestId = 0;

  DateTime get now => _nowProvider();

  VisibleWeeklyScheduleSnapshot? get visibleScheduleSnapshot =>
      _visibleScheduleSnapshot;

  bool get visibleWeekNeedsInitialFetch {
    if (!_hasCurrentDateRange) {
      return false;
    }
    if (!scheduleSourceProvider.didSetupCorrectly() ||
        !scheduleSourceProvider.currentScheduleSource.canQuery()) {
      return false;
    }
    return _needsInitialFetchForWindow(currentDateStart, currentDateEnd);
  }

  Timer? _errorResetTimer;
  Timer? _updateNowTimer;
  Timer? _visibleRefreshTimer;
  Timer? _initialRefreshTimer;

  bool _isDisposed = false;

  final CancelableMutex _updateMutex = CancelableMutex();

  DateTime? _widgetLockedStart;
  DateTime? _widgetLockedEnd;
  DateTime? _widgetLockExpiresAt;
  int _visibleUpdateRequestId = 0;

  DateTime? lastRequestedStart;
  DateTime? lastRequestedEnd;

  bool _initialized = false;
  bool _initializationComplete = false;
  DateTime? _lastWarmedWeekStart;

  WeeklyScheduleViewModel(
    this.scheduleProvider,
    this.scheduleSourceProvider, {
    DateTime Function()? nowProvider,
  }) : _nowProvider = nowProvider ?? DateTime.now {
    final initialStart = _resolveInitialWeekStart(nowProvider);
    currentDateStart = initialStart;
    currentDateEnd = toNextWeek(initialStart);
  }

  static DateTime _resolveInitialWeekStart(DateTime Function()? nowProvider) {
    final now = (nowProvider ?? DateTime.now)();
    return toStartOfDay(toDayOfWeek(now, DateTime.monday));
  }

  Future<void> prepareCachedSchedule() async {
    if (_isDisposed) return;
    if (_hasUserSelectedWeek) return;
    final sourceGeneration = _scheduleSourceGeneration;
    final visibleStateRequestId = _visibleStateRequestId;
    final start = toStartOfDay(toDayOfWeek(now, DateTime.monday));
    final end = toNextWeek(start);
    currentDateStart = start;
    currentDateEnd = end;

    final cachedSchedule =
        _memoryWeekCache[_windowKey(start, end)] ??
        await scheduleProvider.getCachedSchedule(start, end);
    if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) return;
    _applyVisibleSchedule(
      cachedSchedule,
      start,
      end,
      visibleStateRequestId: visibleStateRequestId,
    );
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    scheduleSourceProvider.addDidChangeScheduleSourceCallback(
      _onDidChangeScheduleSource,
    );
    try {
      await _initViewModel();
    } catch (error, trace) {
      initializeFailed = true;
      notifyIfMounted("initializeFailed");
      _debugScheduleError("Weekly schedule init failed", error, trace);
      await reportException(error, trace);
    } finally {
      _initializationComplete = true;
    }
  }

  bool get isInitializationComplete => _initializationComplete;

  static WeeklyDisplayRange resolveWeeklyDisplayRange(
    DateTime referenceStart,
    Schedule? schedule,
  ) {
    final weekStart = toStartOfDay(
      toDayOfWeek(referenceStart, DateTime.monday),
    );
    final weekEnd = toStartOfDay(toDayOfWeek(referenceStart, DateTime.friday));

    if (schedule == null) {
      return WeeklyDisplayRange(weekStart, weekEnd);
    }

    var displayEnd = weekEnd;
    final saturday = toStartOfDay(
      toDayOfWeek(referenceStart, DateTime.saturday),
    );
    final sunday = toStartOfDay(toDayOfWeek(referenceStart, DateTime.sunday));

    if (_hasEntriesOnDay(schedule, sunday)) {
      displayEnd = sunday;
    } else if (_hasEntriesOnDay(schedule, saturday)) {
      displayEnd = saturday;
    }

    return WeeklyDisplayRange(weekStart, displayEnd);
  }

  Future<void> _initViewModel() async {
    final sourceGeneration = _scheduleSourceGeneration;
    await PerformanceTelemetry.instance.measureTask(
      'schedule.open',
      args: {'sourceType': _coarseSourceType()},
      action: (task) async {
        // Initialization is deferred to idle time. If the student already
        // paged to another week, keep that week instead of snapping back.
        if (!_hasUserSelectedWeek) {
          currentDateStart = toStartOfDay(toDayOfWeek(now, DateTime.monday));
          currentDateEnd = toNextWeek(currentDateStart);
        }
        final start = currentDateStart;
        final end = currentDateEnd;
        final visibleStateRequestId = _visibleStateRequestId;
        try {
          final lastCachedSchedule = _memoryWeekCache[_windowKey(start, end)];
          if (lastCachedSchedule != null) {
            _applyVisibleSchedule(
              lastCachedSchedule,
              start,
              end,
              visibleStateRequestId: visibleStateRequestId,
            );
          }
          var cachedSchedule = await scheduleProvider.getCachedSchedule(
            start,
            end,
          );
          if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) return;
          _applyVisibleSchedule(
            cachedSchedule,
            start,
            end,
            visibleStateRequestId: visibleStateRequestId,
          );
          _scheduleInitialRefresh();
          ensureUpdateNowTimerRunning();
          _ensureWindowRefreshTimer();
        } catch (error, trace) {
          if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) return;
          initializeFailed = true;
          notifyIfMounted("initializeFailed");
          _debugScheduleError("Weekly schedule init failed", error, trace);
          await reportException(error, trace);
          ensureUpdateNowTimerRunning();
          _ensureWindowRefreshTimer();
          task.setCoarseStatus('network_error');
          await task.fail(error, includeErrorMessage: false);
        }
      },
    );
  }

  /// Synchronously records the week the student navigated to so the header,
  /// Current week shortcut and refresh target follow the pager immediately,
  /// even before that week's cached entries are read.
  void _commitVisibleWeek(DateTime start, DateTime end) {
    _hasUserSelectedWeek = true;
    if (_widgetLockExpiresAt != null &&
        (_widgetLockedStart != start || _widgetLockedEnd != end)) {
      // The student left the widget's week; its fetch lock must not block
      // the new week's initial load.
      _widgetLockedStart = null;
      _widgetLockedEnd = null;
      _widgetLockExpiresAt = null;
    }
    if (_hasCurrentDateRange &&
        currentDateStart == start &&
        currentDateEnd == end) {
      return;
    }
    currentDateStart = start;
    currentDateEnd = end;
    _hasCurrentDateRange = true;
    _visibleRefreshTimer?.cancel();
    _cancelVisibleRetry(resetAttempts: true);
    _queryFailureAnnounced = false;
    _setVisibleWeekNotice(null);
    // A memory-cached week is applied within the same task, which repaints the
    // header together with the grid. Only announce the week separately when the
    // cache read has to wait for storage.
    if (!_memoryWeekCache.containsKey(_windowKey(start, end))) {
      notifyIfMounted("visibleWeek");
    }
  }

  void _scheduleInitialRefresh() {
    _initialRefreshTimer?.cancel();
    _initialRefreshTimer = Timer(_initialRefreshDelay, () async {
      if (_isDisposed) return;
      try {
        if (!scheduleSourceProvider.didSetupCorrectly()) {
          return;
        }
        await updateSchedule(currentDateStart, currentDateEnd);
      } catch (error, trace) {
        _debugScheduleError("Weekly schedule refresh failed", error, trace);
        await reportException(error, trace);
      }
    });
  }

  void _ensureWindowRefreshTimer() {
    _windowRefreshTimer?.cancel();
    _windowRefreshTimer = Timer.periodic(
      const Duration(minutes: 15),
      (_) => refreshWidgetRangeInBackground(),
    );
  }

  Future<void> refreshWidgetRangeInBackground() async {
    if (_isDisposed) return;
    var start = toStartOfDay(now);
    var end = addDays(start, 14);
    try {
      await updateSchedule(start, end, force: true, applyToVisibleState: false);
    } catch (error, trace) {
      _debugScheduleError(
        "Weekly schedule widget refresh failed",
        error,
        trace,
      );
      await reportException(error, trace);
    }
  }

  Future<void> _onDidChangeScheduleSource(
    ScheduleSource newSource,
    bool setupSuccess,
  ) async {
    if (_isDisposed) return;
    final sourceGeneration = ++_scheduleSourceGeneration;
    _visibleRefreshTimer?.cancel();
    _refreshInFlightByWindow.clear();
    _prefetchInFlight.clear();
    _memoryWeekCache.clear();
    _windowFreshnessGates.clear();
    _knownFetchedWindows.clear();
    _lastWarmedWeekStart = null;
    _entryRefreshGate.reset();
    _cancelVisibleRetry(resetAttempts: true);
    _queryFailureAnnounced = false;
    _setVisibleWeekNotice(null);
    if (!setupSuccess) {
      _updateMutex.cancel();
      _initialRefreshTimer?.cancel();
      _errorResetTimer?.cancel();
      _queuedVisibleScheduleResult = null;
      _isVisiblePaging = false;
      _visibleStateRequestId++;
      isUpdating = false;
      updateFailed = false;
      _setSchedule(null, currentDateStart, currentDateEnd);
      return;
    }
    try {
      await _openWeekFromCache(currentDateStart, currentDateEnd, reload: true);
      if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) return;
      await updateSchedule(currentDateStart, currentDateEnd, force: true);
    } catch (error, trace) {
      if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) return;
      _debugScheduleError(
        "Weekly schedule source refresh failed",
        error,
        trace,
      );
      await reportException(error, trace);
    }
  }

  void beginVisiblePaging() {
    if (_isDisposed) return;
    _isVisiblePaging = true;
    _queuedVisibleScheduleResult = null;
  }

  void endVisiblePaging(DateTime settledStart, DateTime settledEnd) {
    if (!_isVisiblePaging) return;
    _isVisiblePaging = false;

    final queuedResult = _queuedVisibleScheduleResult;
    _queuedVisibleScheduleResult = null;
    if (queuedResult == null ||
        queuedResult.start != settledStart ||
        queuedResult.end != settledEnd ||
        queuedResult.visibleStateRequestId != _visibleStateRequestId ||
        !_isCurrentScheduleSourceGeneration(queuedResult.sourceGeneration)) {
      return;
    }

    _setSchedule(queuedResult.schedule, queuedResult.start, queuedResult.end);
  }

  void _setSchedule(Schedule? schedule, DateTime start, DateTime end) {
    if (schedule != null && initializeFailed) {
      initializeFailed = false;
      notifyIfMounted("initializeFailed");
    }
    final previousScheduleStart = _weekScheduleStart;
    final shouldWarmAdjacent =
        previousScheduleStart != null &&
        !isAtSameDay(previousScheduleStart, start);
    weekSchedule = schedule;
    if (schedule != null) {
      _memoryWeekCache[_windowKey(start, end)] = schedule;
    } else {
      _memoryWeekCache.remove(_windowKey(start, end));
    }
    didUpdateScheduleIntoFuture =
        previousScheduleStart != null && previousScheduleStart.isBefore(start);
    _hasCurrentDateRange = true;
    _weekScheduleStart = start;
    _weekScheduleEnd = end;
    currentDateStart = start;
    currentDateEnd = end;
    _evictDistantWindowData(start);

    late final WeeklyDisplayRange displayRange;
    var nextDisplayStartHour = displayStartHour;
    var nextDisplayEndHour = displayEndHour;

    final visibleSchedule = weekSchedule;
    if (visibleSchedule != null) {
      displayRange = resolveWeeklyDisplayRange(
        currentDateStart,
        visibleSchedule,
      );

      nextDisplayStartHour = visibleSchedule.getStartTime()?.hour ?? 23;
      nextDisplayStartHour = min(7, nextDisplayStartHour);

      nextDisplayEndHour = visibleSchedule.getEndTime()?.hour ?? 0;
      nextDisplayEndHour = max(nextDisplayEndHour + 1, 17);
    } else {
      displayRange = resolveWeeklyDisplayRange(currentDateStart, null);
    }

    clippedDateStart = displayRange.start;
    clippedDateEnd = displayRange.end;
    displayStartHour = nextDisplayStartHour;
    displayEndHour = nextDisplayEndHour;

    final previousSnapshot = _visibleScheduleSnapshot;
    final nextSnapshot = VisibleWeeklyScheduleSnapshot.fromSchedule(
      version: _visibleScheduleVersion + 1,
      weekStart: currentDateStart,
      weekEnd: currentDateEnd,
      displayStart: displayRange.start,
      displayEnd: displayRange.end,
      displayStartHour: displayStartHour,
      displayEndHour: displayEndHour,
      schedule: weekSchedule,
    );
    final visibleSnapshotChanged =
        previousSnapshot == null ||
        !previousSnapshot.hasSameVisibleContent(nextSnapshot);
    if (visibleSnapshotChanged) {
      _visibleScheduleVersion += 1;
      _visibleScheduleSnapshot = nextSnapshot.withVersion(
        _visibleScheduleVersion,
      );
      notifyIfMounted("weekSchedule");
    } else {
      _visibleScheduleSnapshot = nextSnapshot.withVersion(
        _visibleScheduleVersion,
      );
    }

    if (shouldWarmAdjacent && _lastWarmedWeekStart != start) {
      _lastWarmedWeekStart = start;
      unawaited(_warmAdjacentWeeks(start));
    }
  }

  void _applyVisibleSchedule(
    Schedule? schedule,
    DateTime start,
    DateTime end, {
    int? sourceGeneration,
    int? visibleStateRequestId,
  }) {
    if (_isDisposed) return;
    if (sourceGeneration != null &&
        !_isCurrentScheduleSourceGeneration(sourceGeneration)) {
      return;
    }
    if (visibleStateRequestId != null &&
        visibleStateRequestId != _visibleStateRequestId) {
      return;
    }
    if (_hasUserSelectedWeek &&
        (currentDateStart != start || currentDateEnd != end)) {
      return;
    }

    if (_isVisiblePaging) {
      if (currentDateStart != start || currentDateEnd != end) {
        return;
      }
      _queuedVisibleScheduleResult = _QueuedVisibleScheduleResult(
        schedule: schedule,
        start: start,
        end: end,
        sourceGeneration: sourceGeneration ?? _scheduleSourceGeneration,
        visibleStateRequestId: visibleStateRequestId ?? _visibleStateRequestId,
      );
      return;
    }

    _setSchedule(schedule, start, end);
  }

  Future openWeekContaining(
    DateTime date, {
    bool Function()? isCurrentRequest,
  }) async {
    final weekStart = toStartOfDay(toDayOfWeek(date, DateTime.monday));
    final weekEnd = toNextWeek(weekStart);
    if (isCurrentRequest?.call() == false) return;
    _commitVisibleWeek(weekStart, weekEnd);
    final requestId = await _openWeekFromCache(
      weekStart,
      weekEnd,
      isCurrentRequest: isCurrentRequest,
    );
    await _scheduleVisibleRefreshAfterOpen(
      weekStart,
      weekEnd,
      requestId: requestId,
      isCurrentRequest: isCurrentRequest,
    );
  }

  Future<void> refreshVisibleWeek() {
    return updateSchedule(
      currentDateStart,
      currentDateEnd,
      force: true,
      awaitRefresh: true,
    );
  }

  Future openWeekContainingFromWidget(DateTime date) async {
    final weekStart = toStartOfDay(toDayOfWeek(date, DateTime.monday));
    final weekEnd = toNextWeek(weekStart);
    _lockWidgetWeek(weekStart, weekEnd);
    _commitVisibleWeek(weekStart, weekEnd);
    _updateMutex.cancel();
    _visibleRefreshTimer?.cancel();

    final requestId = await _openWeekFromCache(weekStart, weekEnd);
    if (requestId == _visibleStateRequestId) {
      await updateSchedule(weekStart, weekEnd, force: true);
    }
  }

  Future<int> _openWeekFromCache(
    DateTime start,
    DateTime end, {
    bool Function()? isCurrentRequest,
    bool reload = false,
  }) async {
    final sourceGeneration = _scheduleSourceGeneration;
    final visibleStateRequestId = ++_visibleStateRequestId;
    await PerformanceTelemetry.instance.measureTask(
      'schedule.week.change',
      args: {
        'weekOffset': _weekOffsetFromCurrent(start),
        'sourceType': _coarseSourceType(),
      },
      action: (_) async {
        try {
          final cacheKey = _windowKey(start, end);
          final memorySchedule = reload ? null : getCachedWeek(start, end);
          final cachedSchedule = await PerformanceTelemetry.instance
              .measureTask(
                'schedule.cache.read',
                args: {
                  'isCacheHit': memorySchedule != null,
                  'weekOffset': _weekOffsetFromCurrent(start),
                  'sourceType': _coarseSourceType(),
                },
                action: (task) async {
                  final schedule =
                      memorySchedule ??
                      await scheduleProvider.getCachedSchedule(start, end);
                  task.setData('cachedEntryCount', schedule.entries.length);
                  return schedule;
                },
              );
          if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) return;
          if (visibleStateRequestId != _visibleStateRequestId) return;
          if (isCurrentRequest != null && !isCurrentRequest()) return;
          _memoryWeekCache[cacheKey] = cachedSchedule;
          _applyVisibleSchedule(
            cachedSchedule,
            start,
            end,
            sourceGeneration: sourceGeneration,
            visibleStateRequestId: visibleStateRequestId,
          );
        } catch (error, trace) {
          _debugScheduleError("Failed to open cached week", error, trace);
          await reportException(error, trace);
        }
      },
    );
    return visibleStateRequestId;
  }

  Future updateSchedule(
    DateTime start,
    DateTime end, {
    bool force = false,
    bool applyToVisibleState = true,
    bool awaitRefresh = false,
  }) async {
    if (_isDisposed) return;

    if (_shouldSkipUpdate(start, end)) {
      return;
    }

    final nowValue = now;
    if (!_updateRequestGate.shouldAllow(start, end, nowValue, force: force)) {
      return;
    }

    if (!force && !_entryRefreshGate.isStale(start, end, nowValue)) {
      return;
    }

    lastRequestedEnd = end;
    lastRequestedStart = start;

    final sourceGeneration = _scheduleSourceGeneration;
    final visibleStateRequestId = _visibleStateRequestId;
    final refreshKey = _refreshKey(start, end, sourceGeneration);
    final inFlightRefresh = _refreshInFlightByWindow[refreshKey];
    if (inFlightRefresh != null && !inFlightRefresh.token.isCancelled()) {
      final joinFuture = _completeRefresh(
        inFlightRefresh.future,
        start,
        end,
        sourceGeneration: sourceGeneration,
        visibleStateRequestId: visibleStateRequestId,
        visibleUpdateRequestId: applyToVisibleState
            ? _beginVisibleUpdate()
            : null,
      );
      if (awaitRefresh) {
        await joinFuture;
      } else {
        unawaited(joinFuture);
      }
      return;
    }

    await _updateMutex.acquireAndCancelOther();

    if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) {
      _updateMutex.release();
      return;
    }

    if (lastRequestedStart != start || lastRequestedEnd != end) {
      _updateMutex.release();
      return;
    }

    int? visibleUpdateRequestId;
    var launchedBackgroundRefresh = false;

    try {
      if (applyToVisibleState) {
        visibleUpdateRequestId = _beginVisibleUpdate();
      }

      if (!scheduleSourceProvider.didSetupCorrectly()) {
        if (applyToVisibleState) {
          updateFailed = true;
          notifyIfMounted("updateFailed");
          _cancelErrorInFuture();
        }
        _updateMutex.cancel();
        return;
      }

      launchedBackgroundRefresh = await _doUpdateSchedule(
        start,
        end,
        visibleUpdateRequestId: visibleUpdateRequestId,
        applyToVisibleState: applyToVisibleState,
        awaitRefresh: awaitRefresh,
        forceRefresh: force,
        sourceGeneration: sourceGeneration,
        visibleStateRequestId: visibleStateRequestId,
        origin: applyToVisibleState
            ? ScheduleRefreshOrigin.userBrowsing
            : ScheduleRefreshOrigin.foregroundMaintenance,
      );
    } finally {
      _updateMutex.release();
      if (applyToVisibleState && !launchedBackgroundRefresh) {
        _endVisibleUpdateIfCurrent(visibleUpdateRequestId);
      }
    }
  }

  Future<bool> _doUpdateSchedule(
    DateTime start,
    DateTime end, {
    int? visibleUpdateRequestId,
    bool applyToVisibleState = true,
    bool awaitRefresh = false,
    bool forceRefresh = false,
    required int sourceGeneration,
    required int visibleStateRequestId,
    ScheduleRefreshOrigin origin = ScheduleRefreshOrigin.userBrowsing,
  }) async {
    final task = PerformanceTelemetry.instance.startTask(
      'schedule.refresh',
      args: {
        'weekOffset': _weekOffsetFromCurrent(start),
        'applyToVisibleState': applyToVisibleState,
        'isForcedRefresh': forceRefresh,
        'sourceType': _coarseSourceType(),
      },
    );

    var cancellationToken = _updateMutex.token;

    var cacheKey = _windowKey(start, end);
    var cachedSchedule = await PerformanceTelemetry.instance.measureTask(
      'schedule.cache.read',
      args: {
        'isCacheHit': _memoryWeekCache.containsKey(cacheKey),
        'weekOffset': _weekOffsetFromCurrent(start),
        'sourceType': _coarseSourceType(),
      },
      action: (cacheTask) async {
        final schedule =
            _memoryWeekCache[cacheKey] ??
            await scheduleProvider.getCachedSchedule(start, end);
        cacheTask.setData('cachedEntryCount', schedule.entries.length);
        return schedule;
      },
    );
    cancellationToken.throwIfCancelled();
    if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) return false;
    _memoryWeekCache[cacheKey] = cachedSchedule;
    if (_isDisposed) return false;

    if (applyToVisibleState) {
      _applyVisibleSchedule(
        cachedSchedule,
        start,
        end,
        sourceGeneration: sourceGeneration,
        visibleStateRequestId: visibleStateRequestId,
      );
    }

    final nowValue = now;
    final shouldForceFetch =
        forceRefresh ||
        awaitRefresh ||
        (cachedSchedule.entries.isEmpty &&
            scheduleSourceProvider.currentScheduleSource.canQuery() &&
            !await _isKnownFetchedWindow(start, end));
    final isStale = shouldForceFetch || _isWindowStale(start, end, nowValue);

    if (!isStale) {
      unawaited(task.finish());
      return false;
    }

    final fetched = _readScheduleFromServiceDeduped(
      start,
      end,
      sourceGeneration,
      cancellationToken,
      task,
      origin: origin,
    );
    final refreshFuture =
        _completeRefresh(
          fetched,
          start,
          end,
          sourceGeneration: sourceGeneration,
          visibleStateRequestId: visibleStateRequestId,
          visibleUpdateRequestId: visibleUpdateRequestId,
        ).whenComplete(() async {
          if (!task.isFinished) await task.finish();
        });

    if (awaitRefresh) {
      await refreshFuture;
    } else {
      unawaited(refreshFuture);
    }

    return true;
  }

  int _beginVisibleUpdate() {
    final requestId = ++_visibleUpdateRequestId;
    if (!isUpdating) {
      isUpdating = true;
      notifyIfMounted("isUpdating");
    }
    return requestId;
  }

  void _endVisibleUpdateIfCurrent(int? requestId) {
    if (requestId != _visibleUpdateRequestId || !isUpdating) return;
    isUpdating = false;
    notifyIfMounted("isUpdating");
  }

  Future<void> _completeRefresh(
    Future<ScheduleQueryResult?> pending,
    DateTime start,
    DateTime end, {
    required int sourceGeneration,
    required int visibleStateRequestId,
    required int? visibleUpdateRequestId,
  }) async {
    try {
      final result = await pending;
      if (visibleUpdateRequestId == null ||
          visibleUpdateRequestId != _visibleUpdateRequestId ||
          !_isCurrentScheduleSourceGeneration(sourceGeneration) ||
          visibleStateRequestId != _visibleStateRequestId ||
          currentDateStart != start ||
          currentDateEnd != end) {
        return;
      }

      if (result != null) {
        _applyVisibleSchedule(
          result.schedule,
          start,
          end,
          sourceGeneration: sourceGeneration,
          visibleStateRequestId: visibleStateRequestId,
        );
        if (result.isComplete) _entryRefreshGate.markFetched(start, end, now);
      }
      _reportVisibleRefreshOutcome(result);
      if (result != null) _announceQueryErrors(start, result);
    } on OperationCancelledException {
      return;
    } catch (error, trace) {
      await AppDiagnostics.instance.reportCaughtException(
        error,
        trace,
        message: 'Weekly schedule refresh could not be applied',
        tags: {'feature': 'schedule'},
      );
    } finally {
      _endVisibleUpdateIfCurrent(visibleUpdateRequestId);
    }
  }

  void _announceQueryErrors(DateTime start, ScheduleQueryResult result) {
    if (!result.hasError) {
      _queryFailureAnnounced = false;
    } else if (!_queryFailureAnnounced && _queryFailedCallback != null) {
      _queryFailureAnnounced = true;
      _queryFailedCallback!(start, result.schedule.urls.firstOrNull);
    }
  }

  Future<ScheduleQueryResult?> _readScheduleFromServiceDeduped(
    DateTime start,
    DateTime end,
    int sourceGeneration,
    CancellationToken token,
    PerformanceTelemetryTask task, {
    required ScheduleRefreshOrigin origin,
  }) {
    final refreshKey = _refreshKey(start, end, sourceGeneration);
    final existingRefresh = _refreshInFlightByWindow[refreshKey];
    if (existingRefresh != null && !existingRefresh.token.isCancelled()) {
      return existingRefresh.future;
    }

    late final Future<ScheduleQueryResult?> refreshFuture;
    refreshFuture =
        _readScheduleFromService(
          start,
          end,
          sourceGeneration,
          token,
          task,
          origin: origin,
        ).whenComplete(() {
          if (identical(
            _refreshInFlightByWindow[refreshKey]?.future,
            refreshFuture,
          )) {
            _refreshInFlightByWindow.remove(refreshKey);
          }
        });
    _refreshInFlightByWindow[refreshKey] = (
      token: token,
      future: refreshFuture,
    );
    return refreshFuture;
  }

  bool _isCurrentScheduleSourceGeneration(int sourceGeneration) {
    return !_isDisposed && sourceGeneration == _scheduleSourceGeneration;
  }

  Future<ScheduleQueryResult?> _readScheduleFromService(
    DateTime start,
    DateTime end,
    int sourceGeneration,
    CancellationToken token,
    PerformanceTelemetryTask task, {
    required ScheduleRefreshOrigin origin,
  }) async {
    try {
      final result = await scheduleProvider.getUpdatedSchedule(
        start,
        end,
        token,
        origin: origin,
      );
      token.throwIfCancelled();
      if (_isCurrentScheduleSourceGeneration(sourceGeneration)) {
        if (result.isComplete) _markWindowFetched(start, end, now);
        _memoryWeekCache[_windowKey(start, end)] = result.schedule;
      }
      return result;
    } on OperationCancelledException {
      rethrow;
    } catch (error, trace) {
      token.throwIfCancelled();
      task.setCoarseStatus('network_error');
      if (error is! ScheduleQueryFailedException &&
          !shouldSuppressDiagnosticsException(error)) {
        await reportException(error, trace);
        await task.fail(error, includeErrorMessage: false);
      }
      token.throwIfCancelled();
      return null;
    }
  }

  void _reportVisibleRefreshOutcome(ScheduleQueryResult? result) {
    final failed = result == null;
    if (updateFailed != failed) {
      updateFailed = failed;
      notifyIfMounted("updateFailed");
    }
    if (failed) _cancelErrorInFuture();

    _visibleOutcomeSequence++;
    if (result?.isComplete ?? false) {
      _setVisibleWeekNotice(null);
      _cancelVisibleRetry(resetAttempts: true);
      return;
    }

    final hasClasses =
        result?.schedule.entries.isNotEmpty ??
        (_weekScheduleStart == currentDateStart &&
            _weekScheduleEnd == currentDateEnd &&
            (weekSchedule?.entries.isNotEmpty ?? false));
    _setVisibleWeekNotice(
      !hasClasses
          ? _VisibleWeekNotice.loadFailed
          : !failed || visibleWeekIncomplete
          ? _VisibleWeekNotice.incomplete
          : null,
    );
    if (hasClasses && _visibleRetryAttempt >= _visibleRetryDelays.length) {
      // A broken source must not refetch healthy sources indefinitely.
      _cancelVisibleRetry();
    } else {
      _scheduleVisibleRetry();
    }
  }

  void _setVisibleWeekNotice(_VisibleWeekNotice? notice) {
    if (_visibleWeekNotice == notice) return;
    _visibleWeekNotice = notice;
    notifyIfMounted(visibleWeekNoticeProperty);
  }

  /// Retries a failed or incomplete visible week with backoff while the app
  /// is in the foreground, so a week opened offline fills in by itself once
  /// the connection is back. A flapping connection never queues requests:
  /// at most one retry is pending and it targets the week on screen.
  void _scheduleVisibleRetry() {
    final start = currentDateStart;
    final end = currentDateEnd;
    _needsVisibleRetry = true;
    _visibleRetryTimer?.cancel();
    _visibleRetryTimer = null;
    if (!_canAutoRetry) return;
    final delay =
        _visibleRetryDelays[min(
          _visibleRetryAttempt,
          _visibleRetryDelays.length - 1,
        )];
    _visibleRetryAttempt += 1;
    _visibleRetryTimer = Timer(delay, () {
      _visibleRetryTimer = null;
      if (_isDisposed || !_canAutoRetry) return;
      if (currentDateStart != start || currentDateEnd != end) return;
      unawaited(_retryVisibleWeek(start, end));
    });
  }

  Future<void> _retryVisibleWeek(DateTime start, DateTime end) async {
    final outcomeBefore = _visibleOutcomeSequence;
    try {
      await updateSchedule(start, end, force: true, awaitRefresh: true);
    } catch (error, trace) {
      _debugScheduleError("Weekly schedule retry failed", error, trace);
    }
    // Another refresh (e.g. widget maintenance on resume) can cancel this one
    // before it reports an outcome. Rearm so the week is not left failing.
    if (_isDisposed || outcomeBefore != _visibleOutcomeSequence) return;
    if (currentDateStart != start || currentDateEnd != end) return;
    if (_visibleRetryTimer != null) return;
    if (_visibleWeekNotice != null || _needsVisibleRetry) {
      _scheduleVisibleRetry();
    }
  }

  void _cancelVisibleRetry({bool resetAttempts = false}) {
    _visibleRetryTimer?.cancel();
    _visibleRetryTimer = null;
    if (resetAttempts) {
      _visibleRetryAttempt = 0;
      _needsVisibleRetry = false;
    }
  }

  bool get _canAutoRetry => _isInForeground && _isScheduleVisible;

  /// Called by the page when the app moves between foreground and background.
  /// Returning to the app retries a week that is still failing right away.
  void setAppInForeground(bool inForeground) {
    if (_isDisposed || _isInForeground == inForeground) return;
    _isInForeground = inForeground;
    _onAutoRetryAllowanceChanged();
  }

  /// Called when the Schedule section is shown or hidden. Retries only run
  /// while the student can see the week they are for.
  void setScheduleVisible(bool visible) {
    if (_isDisposed || _isScheduleVisible == visible) return;
    _isScheduleVisible = visible;
    _onAutoRetryAllowanceChanged();
  }

  void _onAutoRetryAllowanceChanged() {
    if (!_canAutoRetry) {
      _visibleRetryTimer?.cancel();
      _visibleRetryTimer = null;
      return;
    }
    if (_visibleWeekNotice != null || _needsVisibleRetry) {
      _visibleRetryAttempt = 0;
      unawaited(_retryVisibleWeek(currentDateStart, currentDateEnd));
    }
  }

  Future<void> retryVisibleWeek() {
    _cancelVisibleRetry(resetAttempts: true);
    return _retryVisibleWeek(currentDateStart, currentDateEnd);
  }

  void _cancelErrorInFuture() {
    _errorResetTimer?.cancel();

    _errorResetTimer = Timer(const Duration(seconds: 5), () {
      if (_isDisposed) return;
      updateFailed = false;
      notifyIfMounted("updateFailed");
    });
  }

  void ensureUpdateNowTimerRunning() {
    if (_updateNowTimer == null || !_updateNowTimer!.isActive) {
      _updateNowTimer = Timer.periodic(const Duration(minutes: 1), (_) {
        if (_isDisposed) return;
        notifyIfMounted("now");
      });
    }
  }

  bool _isWindowStale(DateTime start, DateTime end, DateTime now) {
    var gate = _windowFreshnessGates[_windowKey(start, end)];
    return gate == null || gate.isStale(start, end, now);
  }

  bool _needsInitialFetchForWindow(DateTime start, DateTime end) {
    final cacheKey = _windowKey(start, end);
    final schedule = _weekScheduleStart == start && _weekScheduleEnd == end
        ? weekSchedule
        : _memoryWeekCache[cacheKey];
    if (schedule == null || schedule.entries.isNotEmpty) {
      return false;
    }
    return !_knownFetchedWindows.contains(cacheKey);
  }

  void _markWindowFetched(DateTime start, DateTime end, DateTime now) {
    var key = _windowKey(start, end);
    _knownFetchedWindows.add(key);
    var gate = _windowFreshnessGates[key] ??= ScheduleFreshnessGate();
    gate.markFetched(start, end, now);
  }

  Future<bool> _isKnownFetchedWindow(DateTime start, DateTime end) async {
    final key = _windowKey(start, end);
    if (_knownFetchedWindows.contains(key)) {
      return true;
    }

    final sourceGeneration = _scheduleSourceGeneration;
    final queryTime = await scheduleProvider.getLastQueryTimeForWindow(
      start,
      end,
    );
    if (queryTime == null ||
        !_isCurrentScheduleSourceGeneration(sourceGeneration)) {
      return false;
    }

    _markWindowFetched(start, end, queryTime);
    return true;
  }

  Future<bool> _visibleWeekNeedsInitialFetch(
    DateTime start,
    DateTime end,
  ) async {
    if (_isDisposed) return false;
    if (currentDateStart != start || currentDateEnd != end) {
      return false;
    }
    if (!scheduleSourceProvider.didSetupCorrectly() ||
        !scheduleSourceProvider.currentScheduleSource.canQuery()) {
      return false;
    }
    if (!_needsInitialFetchForWindow(start, end)) {
      return false;
    }
    return !await _isKnownFetchedWindow(start, end);
  }

  Future<void> _scheduleVisibleRefreshAfterOpen(
    DateTime start,
    DateTime end, {
    required int requestId,
    bool Function()? isCurrentRequest,
  }) async {
    final sourceGeneration = _scheduleSourceGeneration;
    bool isCurrent() =>
        _isCurrentScheduleSourceGeneration(sourceGeneration) &&
        _visibleStateRequestId == requestId &&
        currentDateStart == start &&
        currentDateEnd == end &&
        (isCurrentRequest?.call() ?? true);

    if (!isCurrent()) return;
    final needsInitialFetch = await _visibleWeekNeedsInitialFetch(start, end);
    if (!isCurrent()) return;

    _visibleRefreshTimer?.cancel();
    _visibleRefreshTimer = Timer(
      needsInitialFetch
          ? _visibleInitialRefreshDelay
          : _visibleRefreshDebounceDelay,
      () async {
        if (!isCurrent()) return;
        if (needsInitialFetch &&
            !await _visibleWeekNeedsInitialFetch(start, end))
          return;
        if (!isCurrent()) return;
        unawaited(updateSchedule(start, end, force: needsInitialFetch));
      },
    );
  }

  String _windowKey(DateTime start, DateTime end) {
    return '${start.toIso8601String()}_${end.toIso8601String()}';
  }

  String _refreshKey(DateTime start, DateTime end, int sourceGeneration) {
    return '$sourceGeneration:${_windowKey(start, end)}';
  }

  Future<void> _warmAdjacentWeeks(DateTime weekStart) async {
    if (_isDisposed) return;
    final sourceGeneration = _scheduleSourceGeneration;
    final previousStart = toPreviousWeek(weekStart);
    final nextStart = toNextWeek(weekStart);
    final previousEnd = toNextWeek(previousStart);
    final nextEnd = toNextWeek(nextStart);

    final previousKey = _windowKey(previousStart, previousEnd);
    final nextKey = _windowKey(nextStart, nextEnd);

    if (!_memoryWeekCache.containsKey(previousKey)) {
      try {
        final schedule = await scheduleProvider.getCachedSchedule(
          previousStart,
          previousEnd,
        );
        if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) return;
        _memoryWeekCache[previousKey] = schedule;
      } catch (_) {}
    }

    if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) return;

    if (!_memoryWeekCache.containsKey(nextKey)) {
      try {
        final schedule = await scheduleProvider.getCachedSchedule(
          nextStart,
          nextEnd,
        );
        if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) return;
        _memoryWeekCache[nextKey] = schedule;
      } catch (_) {}
    }

    _evictDistantWindowData(weekStart);
  }

  Schedule? getCachedWeek(DateTime start, DateTime end) {
    final cacheKey = _windowKey(start, end);
    final cachedSchedule = _memoryWeekCache[cacheKey];
    if (cachedSchedule != null) {
      return cachedSchedule;
    }

    if (_weekScheduleStart == start && _weekScheduleEnd == end) {
      return weekSchedule;
    }
    return null;
  }

  Future<void> prefetchWeek(DateTime start, DateTime end) async {
    if (_isDisposed) return;
    final cacheKey = _windowKey(start, end);
    if (_memoryWeekCache.containsKey(cacheKey)) {
      return;
    }

    final existingRequest = _prefetchInFlight[cacheKey];
    if (existingRequest != null) {
      await existingRequest;
      return;
    }

    final request = _prefetchWeekInternal(cacheKey, start, end);
    _prefetchInFlight[cacheKey] = request;
    await request;
  }

  Future<void> _prefetchWeekInternal(
    String cacheKey,
    DateTime start,
    DateTime end,
  ) async {
    final sourceGeneration = _scheduleSourceGeneration;
    try {
      final schedule = await scheduleProvider.getCachedSchedule(start, end);
      if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) return;
      _memoryWeekCache[cacheKey] = schedule;
    } catch (_) {
      // Best-effort warmup only.
    } finally {
      if (_isCurrentScheduleSourceGeneration(sourceGeneration)) {
        _prefetchInFlight.remove(cacheKey);
      }
    }
  }

  void _evictDistantWindowData(DateTime centerWeekStart) {
    if (_memoryWeekCache.length <= _maxRetainedWeeks &&
        _windowFreshnessGates.length <= _maxRetainedWeeks) {
      return;
    }

    final sortedKeys = _memoryWeekCache.keys.toList()
      ..sort((a, b) {
        final distanceA = _windowDistanceFromCenter(a, centerWeekStart).abs();
        final distanceB = _windowDistanceFromCenter(b, centerWeekStart).abs();
        return distanceA.compareTo(distanceB);
      });

    final retained = sortedKeys.take(_maxRetainedWeeks).toSet();
    _memoryWeekCache.removeWhere((key, _) => !retained.contains(key));
    _windowFreshnessGates.removeWhere((key, _) => !retained.contains(key));
    _knownFetchedWindows.removeWhere((key) => !retained.contains(key));
  }

  int _windowDistanceFromCenter(String key, DateTime centerWeekStart) {
    final separator = key.indexOf('_');
    if (separator <= 0) return 1 << 20;

    final startString = key.substring(0, separator);
    final parsedStart = DateTime.tryParse(startString);
    if (parsedStart == null) return 1 << 20;

    return parsedStart.difference(centerWeekStart).inDays ~/ 7;
  }

  @override
  void dispose() {
    _isDisposed = true;

    scheduleSourceProvider.removeDidChangeScheduleSourceCallback(
      _onDidChangeScheduleSource,
    );

    _updateMutex.cancel();

    _updateNowTimer?.cancel();
    _windowRefreshTimer?.cancel();
    _visibleRefreshTimer?.cancel();
    _initialRefreshTimer?.cancel();
    _visibleRetryTimer?.cancel();

    _errorResetTimer?.cancel();
    _prefetchInFlight.clear();
    _refreshInFlightByWindow.clear();

    super.dispose();
  }

  void setQueryFailedCallback(
    void Function(DateTime weekStart, String? browserUrl)? callback,
  ) {
    _queryFailedCallback = callback;
  }

  ScheduleEntry? resolveEntryFromPayload(WidgetScheduleEntryPayload payload) {
    final schedule = weekSchedule;
    if (schedule == null) return null;
    return resolveScheduleEntry(schedule.entries, payload);
  }

  void _lockWidgetWeek(DateTime start, DateTime end) {
    _widgetLockedStart = start;
    _widgetLockedEnd = end;
    _widgetLockExpiresAt = now.add(const Duration(seconds: 6));
  }

  bool _shouldSkipUpdate(DateTime start, DateTime end) {
    final expiresAt = _widgetLockExpiresAt;
    if (expiresAt == null) return false;
    if (now.isAfter(expiresAt)) {
      _widgetLockedStart = null;
      _widgetLockedEnd = null;
      _widgetLockExpiresAt = null;
      return false;
    }
    if (_widgetLockedStart == null || _widgetLockedEnd == null) return false;
    return _widgetLockedStart != start || _widgetLockedEnd != end;
  }

  int _weekOffsetFromCurrent(DateTime weekStart) {
    final currentWeekStart = toStartOfDay(toDayOfWeek(now, DateTime.monday));
    return toStartOfDay(weekStart).difference(currentWeekStart).inDays ~/ 7;
  }

  String _coarseSourceType() {
    try {
      switch (scheduleSourceProvider.currentScheduleSourceType) {
        case ScheduleSourceType.Rapla:
          return 'rapla';
        case ScheduleSourceType.Ical:
          return 'ical';
        case ScheduleSourceType.Dualis:
        case ScheduleSourceType.None:
          return 'unknown';
      }
    } catch (_) {
      return 'unknown';
    }
  }
}

class WeeklyDisplayRange {
  final DateTime start;
  final DateTime end;

  WeeklyDisplayRange(this.start, this.end);
}

enum _VisibleWeekNotice { loadFailed, incomplete }

class _QueuedVisibleScheduleResult {
  final Schedule? schedule;
  final DateTime start;
  final DateTime end;
  final int sourceGeneration;
  final int visibleStateRequestId;

  const _QueuedVisibleScheduleResult({
    required this.schedule,
    required this.start,
    required this.end,
    required this.sourceGeneration,
    required this.visibleStateRequestId,
  });
}

bool _hasEntriesOnDay(Schedule schedule, DateTime dayStart) {
  final dayEnd = tomorrow(dayStart);
  return schedule.entries.any(
    (entry) => entry.start.isBefore(dayEnd) && entry.end.isAfter(dayStart),
  );
}
