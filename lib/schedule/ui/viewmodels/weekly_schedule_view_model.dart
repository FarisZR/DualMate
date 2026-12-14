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
import 'package:dualmate/schedule/model/pending_timetable_rename.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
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

Future<void> _reportScheduleError(
  String message,
  Object error,
  StackTrace trace,
) {
  _debugScheduleError(message, error, trace);
  return reportException(error, trace);
}

class WeeklyScheduleViewModel extends BaseViewModel {
  static const visibleWeekNoticeProperty = 'visibleWeekNotice';
  static const Duration _initialRefreshDelay = Duration(seconds: 8);
  static const Duration _visibleInitialRefreshDelay = Duration(
    milliseconds: 80,
  );
  static const Duration _visibleRefreshDebounceDelay = Duration(
    milliseconds: 2500,
  );
  static const int _maxRetainedWeeks = 12;
  static const _windowFreshness = Duration(minutes: 30);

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

  int displayStartHour = 7;
  int displayEndHour = 17;

  void Function(DateTime? weekStart, String? browserUrl)? _queryFailureCallback;
  ScheduleRenamesCallback? _autoKeptRenamesCallback;
  List<PendingTimetableRename> pendingRenames = const [];
  int _pendingRenamesRequestId = 0;

  bool updateFailed = false;
  bool initializeFailed = false;

  _WeekWindow? get _visibleWindow =>
      _windows[_windowKey(currentDateStart, currentDateEnd)];

  bool get visibleWeekLoadFailed =>
      _visibleWindow?.failure == _WeekRefreshFailure.loadFailed;
  bool get visibleWeekIncomplete =>
      _visibleWindow?.failure == _WeekRefreshFailure.incomplete;

  static const List<Duration> _visibleRetryDelays = <Duration>[
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 15),
    Duration(seconds: 30),
  ];
  Timer? _visibleRetryTimer;
  int _visibleRetryAttempt = 0;
  bool _isScheduleVisible = true;
  bool _isInForeground = true;
  bool _queryFailureAnnounced = false;

  bool isUpdating = false;
  final ScheduleUpdateRequestGate _updateRequestGate =
      ScheduleUpdateRequestGate(minInterval: const Duration(seconds: 1));
  Schedule? weekSchedule;
  final _windows = <_WindowKey, _WeekWindow>{};
  final _prefetchInFlight = <_WindowKey, Future<void>>{};
  final Map<
    ({int generation, _WindowKey window}),
    ({CancellationToken token, Future<ScheduleQueryResult?> future})
  >
  _refreshInFlightByWindow = {};
  int _scheduleSourceGeneration = 0;
  Timer? _windowRefreshTimer;

  VisibleWeeklyScheduleSnapshot? _visibleScheduleSnapshot;
  bool _isVisiblePaging = false;
  _QueuedVisibleScheduleResult? _queuedVisibleScheduleResult;
  int _visibleStateRequestId = 0;

  DateTime get now => _nowProvider();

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

  DateTime? _lastRequestedStart;
  DateTime? _lastRequestedEnd;

  bool _initialized = false;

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
    return toStartOfWeek(now);
  }

  Future<void> prepareCachedSchedule() async {
    if (_isDisposed) return;
    if (_hasUserSelectedWeek) return;
    final sourceGeneration = _scheduleSourceGeneration;
    final visibleStateRequestId = _visibleStateRequestId;
    final start = toStartOfWeek(now);
    final end = toNextWeek(start);
    currentDateStart = start;
    currentDateEnd = end;

    final loaded = _loadAndApplyCachedSchedule(
      start,
      end,
      sourceGeneration: sourceGeneration,
      visibleStateRequestId: visibleStateRequestId,
    );
    if (loaded is Future<bool>) {
      await loaded;
    }
  }

  FutureOr<bool> _loadAndApplyCachedSchedule(
    DateTime start,
    DateTime end, {
    required int sourceGeneration,
    required int visibleStateRequestId,
  }) {
    final memorySchedule = getCachedWeek(start, end);
    if (memorySchedule != null) {
      return _applyCachedVisibleSchedule(
        memorySchedule,
        start,
        end,
        sourceGeneration: sourceGeneration,
        visibleStateRequestId: visibleStateRequestId,
      );
    }
    return scheduleProvider
        .getCachedSchedule(start, end)
        .then(
          (cachedSchedule) => _applyCachedVisibleSchedule(
            cachedSchedule,
            start,
            end,
            sourceGeneration: sourceGeneration,
            visibleStateRequestId: visibleStateRequestId,
          ),
        );
  }

  bool _applyCachedVisibleSchedule(
    Schedule cachedSchedule,
    DateTime start,
    DateTime end, {
    required int sourceGeneration,
    required int visibleStateRequestId,
  }) {
    if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) return false;
    _applyVisibleSchedule(
      cachedSchedule,
      start,
      end,
      sourceGeneration: sourceGeneration,
      visibleStateRequestId: visibleStateRequestId,
    );
    return true;
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    scheduleSourceProvider.addDidChangeScheduleSourceCallback(
      _onDidChangeScheduleSource,
    );
    scheduleProvider.addRenamesCallback(_handleRenamesEvent);
    try {
      await _initViewModel();
    } catch (error, trace) {
      initializeFailed = true;
      notifyIfMounted("initializeFailed");
      await _reportScheduleError("Weekly schedule init failed", error, trace);
    }
  }

  static WeeklyDisplayRange resolveWeeklyDisplayRange(
    DateTime referenceStart,
    Schedule? schedule,
  ) {
    final weekStart = toStartOfWeek(referenceStart);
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

  /// Hours shown in the grid: 7 to 17, widened to fit every class.
  static ({int start, int end}) resolveDisplayHours(Schedule schedule) {
    var startHour = 7;
    var lastEndHour = 16;
    for (final entry in schedule.entries) {
      startHour = min(startHour, entry.start.hour);
      lastEndHour = max(lastEndHour, entry.end.hour);
    }
    return (start: startHour, end: lastEndHour + 1);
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
          currentDateStart = toStartOfWeek(now);
          currentDateEnd = toNextWeek(currentDateStart);
        }
        final start = currentDateStart;
        final end = currentDateEnd;
        final visibleStateRequestId = _visibleStateRequestId;
        try {
          final loaded = _loadAndApplyCachedSchedule(
            start,
            end,
            sourceGeneration: sourceGeneration,
            visibleStateRequestId: visibleStateRequestId,
          );
          if (!(loaded is Future<bool> ? await loaded : loaded)) return;
          unawaited(_reloadPendingRenames());
          _scheduleInitialRefresh();
          ensureUpdateNowTimerRunning();
          _ensureWindowRefreshTimer();
        } catch (error, trace) {
          if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) return;
          initializeFailed = true;
          notifyIfMounted("initializeFailed");
          await _reportScheduleError(
            "Weekly schedule init failed",
            error,
            trace,
          );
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
    final previousFailure = _visibleWindow?.failure;
    currentDateStart = start;
    currentDateEnd = end;
    _hasCurrentDateRange = true;
    _visibleRefreshTimer?.cancel();
    _cancelVisibleRetry(resetAttempts: true);
    _clearQueryFailure();
    if (updateFailed) {
      _errorResetTimer?.cancel();
      updateFailed = false;
      notifyIfMounted("updateFailed");
    }
    if (_visibleWindow?.failure != previousFailure) {
      notifyIfMounted(visibleWeekNoticeProperty);
    }
    // A memory-cached week is applied within the same task, which repaints the
    // header together with the grid. Only announce the week separately when the
    // cache read has to wait for storage.
    if (_visibleWindow?.schedule == null) {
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
        await _reportScheduleError(
          "Weekly schedule refresh failed",
          error,
          trace,
        );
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
      await _reportScheduleError(
        "Weekly schedule widget refresh failed",
        error,
        trace,
      );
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
    final previousFailure = _visibleWindow?.failure;
    _windows.clear();
    _cancelVisibleRetry(resetAttempts: true);
    _clearQueryFailure();
    if (previousFailure != null) notifyIfMounted(visibleWeekNoticeProperty);
    if (!setupSuccess) {
      _updateMutex.cancel();
      _initialRefreshTimer?.cancel();
      _errorResetTimer?.cancel();
      _queuedVisibleScheduleResult = null;
      _isVisiblePaging = false;
      _visibleStateRequestId++;
      isUpdating = false;
      updateFailed = false;
      _pendingRenamesRequestId++;
      pendingRenames = const [];
      notifyIfMounted('pendingRenames');
      _setSchedule(null, currentDateStart, currentDateEnd);
      return;
    }
    unawaited(_reloadPendingRenames());
    try {
      await _openWeekFromCache(currentDateStart, currentDateEnd, reload: true);
      if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) return;
      await updateSchedule(currentDateStart, currentDateEnd, force: true);
    } catch (error, trace) {
      if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) return;
      await _reportScheduleError(
        "Weekly schedule source refresh failed",
        error,
        trace,
      );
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
    if (start != currentDateStart || end != currentDateEnd) {
      _clearQueryFailure();
    }
    if (schedule != null && initializeFailed) {
      initializeFailed = false;
      notifyIfMounted("initializeFailed");
    }
    weekSchedule = schedule;
    _window(start, end).schedule = schedule;
    _hasCurrentDateRange = true;
    _weekScheduleStart = start;
    _weekScheduleEnd = end;
    currentDateStart = start;
    currentDateEnd = end;
    _evictDistantWindowData(start);

    final displayRange = resolveWeeklyDisplayRange(start, schedule);
    if (schedule != null) {
      final hours = resolveDisplayHours(schedule);
      displayStartHour = hours.start;
      displayEndHour = hours.end;
    }

    clippedDateStart = displayRange.start;
    clippedDateEnd = displayRange.end;

    final previousSnapshot = _visibleScheduleSnapshot;
    final nextSnapshot = VisibleWeeklyScheduleSnapshot(
      weekStart: currentDateStart,
      weekEnd: currentDateEnd,
      displayStart: displayRange.start,
      displayEnd: displayRange.end,
      displayStartHour: displayStartHour,
      displayEndHour: displayEndHour,
      entries: weekSchedule?.entries ?? const <ScheduleEntry>[],
    );
    final visibleSnapshotChanged =
        previousSnapshot == null ||
        !previousSnapshot.hasSameVisibleContent(nextSnapshot);
    if (visibleSnapshotChanged) {
      _visibleScheduleSnapshot = nextSnapshot;
      notifyIfMounted("weekSchedule");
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

  Future<void> openWeekContaining(
    DateTime date, {
    bool Function()? isCurrentRequest,
  }) async {
    final weekStart = toStartOfWeek(date);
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
    if (requestId == _visibleStateRequestId &&
        isCurrentRequest?.call() != false) {
      unawaited(prefetchAdjacentWeeks(weekStart));
    }
  }

  Future<void> refreshVisibleWeek() {
    return updateSchedule(
      currentDateStart,
      currentDateEnd,
      force: true,
      awaitRefresh: true,
    );
  }

  Future<void> openWeekContainingFromWidget(DateTime date) async {
    final weekStart = toStartOfWeek(date);
    final weekEnd = toNextWeek(weekStart);
    _lockWidgetWeek(weekStart, weekEnd);
    _commitVisibleWeek(weekStart, weekEnd);
    _updateMutex.cancel();
    _visibleRefreshTimer?.cancel();

    final requestId = await _openWeekFromCache(weekStart, weekEnd);
    if (requestId != _visibleStateRequestId) return;
    await updateSchedule(weekStart, weekEnd, force: true);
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
          final cachedSchedule = await _readCachedWeek(
            start,
            end,
            reload: reload,
          );
          if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) return;
          if (visibleStateRequestId != _visibleStateRequestId) return;
          if (isCurrentRequest != null && !isCurrentRequest()) return;
          final schedule = _window(start, end).schedule ??= cachedSchedule;
          _applyVisibleSchedule(
            schedule,
            start,
            end,
            sourceGeneration: sourceGeneration,
            visibleStateRequestId: visibleStateRequestId,
          );
        } catch (error, trace) {
          await _reportScheduleError(
            "Failed to open cached week",
            error,
            trace,
          );
        }
      },
    );
    return visibleStateRequestId;
  }

  Future<Schedule> _readCachedWeek(
    DateTime start,
    DateTime end, {
    bool reload = false,
  }) {
    final memorySchedule = reload ? null : getCachedWeek(start, end);
    return PerformanceTelemetry.instance.measureTask(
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
  }

  Future updateSchedule(
    DateTime start,
    DateTime end, {
    bool force = false,
    bool applyToVisibleState = true,
    bool awaitRefresh = false,
    bool automaticRetry = false,
  }) async {
    if (_isDisposed || (automaticRetry && !_canRetryWindow(start, end))) return;

    if (_shouldSkipUpdate(start, end)) {
      return;
    }

    final nowValue = now;
    if (!_updateRequestGate.shouldAllow(start, end, nowValue, force: force)) {
      return;
    }

    _lastRequestedEnd = end;
    _lastRequestedStart = start;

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

    if (_lastRequestedStart != start || _lastRequestedEnd != end) {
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
        automaticRetry: automaticRetry,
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
    required bool automaticRetry,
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

    var cachedSchedule = await _readCachedWeek(start, end);
    cancellationToken.throwIfCancelled();
    if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) return false;
    _window(start, end).schedule = cachedSchedule;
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

    if (!isStale || (automaticRetry && !_canRetryWindow(start, end))) {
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
    required int? visibleUpdateRequestId,
  }) async {
    try {
      final result = await pending;
      if (visibleUpdateRequestId == null ||
          visibleUpdateRequestId != _visibleUpdateRequestId ||
          !_isCurrentScheduleSourceGeneration(sourceGeneration) ||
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
        );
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
    if (!result.affectsRequestedSchedule) {
      _clearQueryFailure();
    } else if (!_queryFailureAnnounced && _queryFailureCallback != null) {
      _queryFailureAnnounced = true;
      _queryFailureCallback!(start, result.browserFallbackUrl);
    }
  }

  void _clearQueryFailure() {
    if (!_queryFailureAnnounced) return;
    _queryFailureAnnounced = false;
    _queryFailureCallback?.call(null, null);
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
        _recordWindowResult(start, end, result);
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
      if (_isCurrentScheduleSourceGeneration(sourceGeneration)) {
        _recordWindowResult(start, end, null);
      }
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

    if (_visibleWindow?.failure == null) {
      _cancelVisibleRetry(resetAttempts: true);
    } else {
      _scheduleVisibleRetry();
    }
  }

  void _recordWindowResult(
    DateTime start,
    DateTime end,
    ScheduleQueryResult? result,
  ) {
    final window = _window(start, end);
    final previousFailure = window.failure;
    window.record(result, now);
    if (currentDateStart == start &&
        currentDateEnd == end &&
        window.failure != previousFailure) {
      notifyIfMounted(visibleWeekNoticeProperty);
    }
  }

  /// Retries a failed or incomplete visible week with backoff while the app
  /// is in the foreground, so a week opened offline fills in by itself once
  /// the connection is back. A flapping connection never queues requests:
  /// at most one retry is pending and it targets the week on screen.
  void _scheduleVisibleRetry() {
    final start = currentDateStart;
    final end = currentDateEnd;
    _cancelVisibleRetry();
    final failure = _visibleWindow?.failure;
    if (!_canAutoRetry || failure == null) return;
    if (failure != _WeekRefreshFailure.loadFailed &&
        _visibleRetryAttempt >= _visibleRetryDelays.length) {
      return;
    }
    final delay =
        _visibleRetryDelays[min(
          _visibleRetryAttempt,
          _visibleRetryDelays.length - 1,
        )];
    _visibleRetryAttempt += 1;
    _visibleRetryTimer = Timer(delay, () {
      _visibleRetryTimer = null;
      unawaited(_retryVisibleWeek(start, end, automatic: true));
    });
  }

  Future<void> _retryVisibleWeek(
    DateTime start,
    DateTime end, {
    required bool automatic,
  }) async {
    final generation = _scheduleSourceGeneration;
    try {
      await updateSchedule(
        start,
        end,
        force: true,
        awaitRefresh: true,
        automaticRetry: automatic,
      );
    } on OperationCancelledException {
      // Another refresh may supersede this attempt before it reports an outcome.
    } catch (error, trace) {
      _debugScheduleError("Weekly schedule retry failed", error, trace);
    }
    // Another refresh (e.g. widget maintenance on resume) can cancel this one
    // before it reports an outcome. Rearm so the week is not left failing.
    if (!_isCurrentScheduleSourceGeneration(generation) ||
        !_canRetryWindow(start, end))
      return;
    if (_visibleRetryTimer != null) return;
    _scheduleVisibleRetry();
  }

  void _cancelVisibleRetry({bool resetAttempts = false}) {
    _visibleRetryTimer?.cancel();
    _visibleRetryTimer = null;
    if (resetAttempts) _visibleRetryAttempt = 0;
  }

  bool get _canAutoRetry => _isInForeground && _isScheduleVisible;

  bool _canRetryWindow(DateTime start, DateTime end) =>
      _canAutoRetry && currentDateStart == start && currentDateEnd == end;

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
      _cancelVisibleRetry();
      return;
    }
    if (_visibleWindow?.failure != null) {
      _visibleRetryAttempt = 0;
      unawaited(
        _retryVisibleWeek(currentDateStart, currentDateEnd, automatic: true),
      );
    }
  }

  Future<void> retryVisibleWeek() {
    _cancelVisibleRetry(resetAttempts: true);
    return _retryVisibleWeek(
      currentDateStart,
      currentDateEnd,
      automatic: false,
    );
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
    final window = _windows[_windowKey(start, end)];
    final fetchedAt = window?.fetchedAt;
    return window?.failure != null ||
        fetchedAt == null ||
        now.difference(fetchedAt).abs() > _windowFreshness;
  }

  bool _needsInitialFetchForWindow(DateTime start, DateTime end) {
    return getCachedWeek(start, end)?.entries.isEmpty == true &&
        _windows[_windowKey(start, end)]?.fetchedAt == null;
  }

  Future<bool> _isKnownFetchedWindow(DateTime start, DateTime end) async {
    if (_windows[_windowKey(start, end)]?.fetchedAt != null) {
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

    _window(start, end).fetchedAt ??= queryTime;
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
    if (!needsInitialFetch && _visibleWindow?.failure != null) {
      _scheduleVisibleRetry();
      return;
    }

    if (needsInitialFetch) _cancelVisibleRetry();
    _visibleRefreshTimer = Timer(
      needsInitialFetch
          ? _visibleInitialRefreshDelay
          : _visibleRefreshDebounceDelay,
      () => unawaited(
        _refreshOpenedWeek(
          start,
          end,
          initial: needsInitialFetch,
          isCurrent: isCurrent,
        ),
      ),
    );
  }

  Future<void> _refreshOpenedWeek(
    DateTime start,
    DateTime end, {
    required bool initial,
    required bool Function() isCurrent,
  }) async {
    if (!isCurrent()) return;
    if (initial &&
        (!await _visibleWeekNeedsInitialFetch(start, end) || !isCurrent()))
      return;
    if (initial && _visibleWindow?.failure != null) {
      await _retryVisibleWeek(start, end, automatic: true);
    } else {
      await updateSchedule(start, end, force: initial);
    }
  }

  _WindowKey _windowKey(DateTime start, DateTime end) =>
      (start: start, end: end);

  _WeekWindow _window(DateTime start, DateTime end) =>
      _windows.putIfAbsent(_windowKey(start, end), _WeekWindow.new);

  ({int generation, _WindowKey window}) _refreshKey(
    DateTime start,
    DateTime end,
    int sourceGeneration,
  ) => (generation: sourceGeneration, window: _windowKey(start, end));

  Future<void> prefetchAdjacentWeeks(DateTime weekStart) async {
    if (_isDisposed) return;
    final sourceGeneration = _scheduleSourceGeneration;
    final previousStart = toPreviousWeek(weekStart);
    final nextStart = toNextWeek(weekStart);
    await Future.wait([
      prefetchWeek(previousStart, weekStart),
      prefetchWeek(nextStart, toNextWeek(nextStart)),
    ]);
    if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) return;
    _evictDistantWindowData(currentDateStart);
  }

  Schedule? getCachedWeek(DateTime start, DateTime end) {
    final cacheKey = _windowKey(start, end);
    final cachedSchedule = _windows[cacheKey]?.schedule;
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
    if (_windows[cacheKey]?.schedule != null) {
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
    _WindowKey cacheKey,
    DateTime start,
    DateTime end,
  ) async {
    final sourceGeneration = _scheduleSourceGeneration;
    try {
      final schedule = await scheduleProvider.getCachedSchedule(start, end);
      if (!_isCurrentScheduleSourceGeneration(sourceGeneration)) return;
      _window(start, end).schedule ??= schedule;
    } catch (_) {
      // Best-effort warmup only.
    } finally {
      if (_isCurrentScheduleSourceGeneration(sourceGeneration)) {
        _prefetchInFlight.remove(cacheKey);
      }
    }
  }

  void _evictDistantWindowData(DateTime centerWeekStart) {
    if (_windows.length <= _maxRetainedWeeks) {
      return;
    }

    final sortedKeys = _windows.keys.toList()
      ..sort((a, b) {
        final distanceA = a.start.difference(centerWeekStart).abs();
        final distanceB = b.start.difference(centerWeekStart).abs();
        return distanceA.compareTo(distanceB);
      });

    final retained = sortedKeys.take(_maxRetainedWeeks).toSet();
    _windows.removeWhere((key, _) => !retained.contains(key));
  }

  @override
  void dispose() {
    _isDisposed = true;

    if (_initialized) {
      scheduleSourceProvider.removeDidChangeScheduleSourceCallback(
        _onDidChangeScheduleSource,
      );
      scheduleProvider.removeRenamesCallback(_handleRenamesEvent);
    }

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

  void setQueryFailureCallback(
    void Function(DateTime? weekStart, String? browserUrl)? callback,
  ) {
    _queryFailureCallback = callback;
  }

  void setAutoKeptRenamesCallback(ScheduleRenamesCallback? callback) =>
      _autoKeptRenamesCallback = callback;

  void _handleRenamesEvent(List<AutoAppliedTimetableRename> autoKept) {
    if (_isDisposed) return;
    _windows.clear();
    if (autoKept.isNotEmpty) _autoKeptRenamesCallback?.call(autoKept);
    unawaited(_reloadPendingRenames());
  }

  Future<void> _reloadPendingRenames() async {
    if (_isDisposed) return;
    final requestId = ++_pendingRenamesRequestId;
    try {
      final loaded = await scheduleProvider.loadPendingRenames();
      if (_isDisposed || requestId != _pendingRenamesRequestId) return;
      if (loaded.length == pendingRenames.length &&
          loaded.indexed.every(
            (e) =>
                e.$2.key == pendingRenames[e.$1].key &&
                e.$2.candidateStart == pendingRenames[e.$1].candidateStart &&
                e.$2.candidateEnd == pendingRenames[e.$1].candidateEnd,
          )) {
        return;
      }
      pendingRenames = List<PendingTimetableRename>.unmodifiable(loaded);
      notifyIfMounted('pendingRenames');
    } catch (error, trace) {
      _debugScheduleError('Failed to load pending renames', error, trace);
    }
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
    final currentWeekStart = toStartOfWeek(now);
    return toStartOfDay(weekStart).difference(currentWeekStart).inDays ~/ 7;
  }

  String _coarseSourceType() {
    try {
      return scheduleSourceProvider.currentScheduleSourceType.telemetryName;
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

typedef _WindowKey = ({DateTime start, DateTime end});

enum _WeekRefreshFailure { loadFailed, incomplete, cachedRefreshFailed }

class _WeekWindow {
  Schedule? schedule;
  DateTime? fetchedAt;
  _WeekRefreshFailure? failure;

  void record(ScheduleQueryResult? result, DateTime now) {
    if (result != null) schedule = result.schedule;
    if (result?.isComplete == true) {
      fetchedAt = now;
      failure = null;
    } else if (schedule?.entries.isNotEmpty != true) {
      failure = _WeekRefreshFailure.loadFailed;
    } else if (result != null || failure == _WeekRefreshFailure.incomplete) {
      failure = _WeekRefreshFailure.incomplete;
    } else {
      failure = _WeekRefreshFailure.cachedRefreshFailed;
    }
  }
}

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
