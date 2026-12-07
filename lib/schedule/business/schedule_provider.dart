import 'dart:collection';
import 'dart:async';
import 'dart:developer' as developer;

import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/logging/crash_reporting.dart';
import 'package:dualmate/common/logging/performance_telemetry.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/business/schedule_diff_calculator.dart';
import 'package:dualmate/schedule/business/schedule_filter.dart';
import 'package:dualmate/schedule/business/schedule_rename_reconciler.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/data/schedule_entry_repository.dart';
import 'package:dualmate/schedule/data/schedule_query_information_repository.dart';
import 'package:dualmate/schedule/model/pending_timetable_rename.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_information.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/model/timetable_configuration.dart';
import 'package:dualmate/schedule/service/schedule_prettifier.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:dualmate/schedule/data/timetable_repository.dart';

typedef ScheduleUpdatedCallback = Future<void> Function(
  Schedule schedule,
  DateTime start,
  DateTime end,
);

typedef ScheduleEntryChangedCallback = Future<void> Function(
  ScheduleDiff scheduleDiff,
  ScheduleRefreshOrigin origin,
);

typedef ScheduleRenamesCallback = void Function(
  List<AutoAppliedTimetableRename> autoKept,
);

enum ScheduleRefreshOrigin {
  userBrowsing,
  foregroundMaintenance,
  backgroundPeriodic,
}

extension ScheduleRefreshOriginNotificationEligibility
    on ScheduleRefreshOrigin {
  bool get mayNotify => this == ScheduleRefreshOrigin.backgroundPeriodic;
}

class ScheduleProvider {
  static const int _maxCachedWindows = 6;

  final PreferencesProvider _preferencesProvider;
  final ScheduleSourceProvider _scheduleSource;
  final ScheduleEntryRepository _scheduleEntryRepository;
  final ScheduleQueryInformationRepository _scheduleQueryInformationRepository;
  final List<ScheduleUpdatedCallback> _scheduleUpdatedCallbacks =
      <ScheduleUpdatedCallback>[];

  final TimetableRepository _timetables;
  final ScheduleFilter _scheduleFilter;

  final List<ScheduleEntryChangedCallback> _scheduleEntryChangedCallbacks =
      <ScheduleEntryChangedCallback>[];
  final List<ScheduleRenamesCallback> _renamesCallbacks =
      <ScheduleRenamesCallback>[];

  final _cachedSchedulesByWindow =
      LinkedHashMap<({int start, int end}), Schedule>();
  int _cacheVersion = 0;

  ScheduleProvider(
    this._scheduleSource,
    this._scheduleEntryRepository,
    this._scheduleQueryInformationRepository,
    this._preferencesProvider,
    this._timetables,
  ) : _scheduleFilter = ScheduleFilter(_timetables) {
    _scheduleSource.addDidChangeScheduleSourceCallback(
      (_, __) => invalidateScheduleCache(),
    );
  }

  Future<Schedule> getCachedSchedule(DateTime start, DateTime end) async {
    final cacheKey = _windowKey(start, end);
    final inMemorySchedule = _cachedSchedulesByWindow.remove(cacheKey);
    if (inMemorySchedule != null) {
      _cachedSchedulesByWindow[cacheKey] = inMemorySchedule;
      return inMemorySchedule;
    }

    final cacheVersion = _cacheVersion;
    var cachedSchedule = await PerformanceTelemetry.instance.measureTask(
      'schedule.cache.read',
      args: {'isCacheHit': false, 'sourceType': _coarseSourceType()},
      action: (task) async {
        final schedule = await _scheduleEntryRepository
            .queryScheduleBetweenDates(start, end);
        task.setData('cachedEntryCount', schedule.entries.length);
        return schedule;
      },
    );

    _debugLog(
      "Read cached schedule with ${cachedSchedule.entries.length} entries",
    );

    cachedSchedule = await PerformanceTelemetry.instance.measureTask(
      'schedule.entries.filter',
      args: {
        'entryCount': cachedSchedule.entries.length,
        'sourceType': _coarseSourceType(),
      },
      action: (task) async {
        final filtered = await _scheduleFilter.filter(cachedSchedule);
        task.setData('filteredEntryCount', filtered.entries.length);
        return filtered;
      },
    );

    _debugLog(
      "Filtered cached schedule has ${cachedSchedule.entries.length} entries",
    );

    if (cacheVersion == _cacheVersion) {
      _cacheWindow(start, end, cachedSchedule);
    }
    return cachedSchedule;
  }

  Future<Schedule> getUnfilteredCachedSchedule(DateTime start, DateTime end) {
    return _scheduleEntryRepository.queryScheduleBetweenDates(start, end);
  }

  Future<DateTime?> getLastQueryTimeForWindow(
    DateTime start,
    DateTime end,
  ) async {
    final queryInformation = await _scheduleQueryInformationRepository
        .getQueryInformationBetweenDates(start, end);

    DateTime? newestQueryTime;
    for (final information in queryInformation) {
      final queryTime = information.queryTime;
      if (newestQueryTime == null || queryTime.isAfter(newestQueryTime)) {
        newestQueryTime = queryTime;
      }
    }

    return newestQueryTime;
  }

  Future<ScheduleQueryResult> getUpdatedSchedule(
    DateTime start,
    DateTime end,
    CancellationToken cancellationToken, {
    ScheduleRefreshOrigin origin = ScheduleRefreshOrigin.userBrowsing,
  }) async {
    final generation = _scheduleSource.sourceGeneration;
    final revision = _scheduleSource.configurationRevision;
    _debugLog(
      "Fetching schedule for ${DateFormat.yMd().format(start)} - ${DateFormat.yMd().format(end)}",
    );
    try {
      final updatedSchedule = await PerformanceTelemetry.instance.measureTask(
        'schedule.remote.fetch',
        args: {'sourceType': _coarseSourceType()},
        successStatusForResult: (result) =>
            result.schedule.entries.isEmpty ? 'empty' : 'success',
        action: (task) async {
          final result = await _scheduleSource.currentScheduleSource
              .querySchedule(start, end, cancellationToken);
          task.setData('loadedEntryCount', result.schedule.entries.length);
          return result;
        },
      );

      var schedule = updatedSchedule.schedule;

      schedule = await PerformanceTelemetry.instance.measureTask(
        'schedule.remote.parse',
        args: {
          'entryCount': schedule.entries.length,
          'sourceType': _coarseSourceType(),
        },
        successStatus: updatedSchedule.errors.isEmpty
            ? 'success'
            : 'parse_error',
        action: (task) async {
          var parsedSchedule = schedule;
          if (await _preferencesProvider.getPrettifySchedule()) {
            parsedSchedule = SchedulePrettifier().prettifySchedule(
              parsedSchedule,
            );
          }
          task.setData('loadedEntryCount', parsedSchedule.entries.length);
          return parsedSchedule;
        },
      );

      _debugLog("Schedule returned with ${schedule.entries.length} entries");
      cancellationToken.throwIfCancelled();
      if (generation != _scheduleSource.sourceGeneration) {
        throw OperationCancelledException();
      }

      _reportParseErrors(updatedSchedule.errors);
      if (!updatedSchedule.isComplete) {
        return await _scheduleSource.withConfiguration(
          generation,
          () => _applyIncompleteRefresh(
            updatedSchedule.withSchedule(schedule),
            start,
            end,
            cancellationToken,
          ),
        );
      }

      var reconciliation = const ScheduleRenameReconciliationResult();
      var pendingRenamesChanged = false;
      var currentSources = const <TimetableConfiguration>[];
      final cacheVersion = await PerformanceTelemetry.instance.measureTask(
        'schedule.state.apply',
        args: {
          'entryCount': schedule.entries.length,
          'sourceType': _coarseSourceType(),
        },
        action: (_) async {
          return _scheduleSource.withConfiguration(generation, () async {
            final previous = await _timetables.persistSchedule(
              schedule,
              start,
              end,
              revision,
            );
            reconciliation = previous.reconciliation;
            pendingRenamesChanged = previous.pendingRenamesChanged;
            currentSources = previous.currentSources;
            if (reconciliation.autoApplied.isNotEmpty) {
              invalidateScheduleCache();
              _scheduleSource.setTimetablesInsideConfiguration(currentSources);
            } else {
              _invalidateRefreshedWindows(start, end, [
                ...previous.schedule.entries,
                ...schedule.entries,
              ]);
            }
            final persistedVersion = _cacheVersion;
            await _notifyChanges(
              schedule,
              origin,
              previous: previous.schedule,
              coverage: previous.coverage,
              previousSources: previous.previousSources,
              currentSources: currentSources,
              reconciliation: reconciliation,
            );
            return persistedVersion;
          });
        },
      );

      schedule = await PerformanceTelemetry.instance.measureTask(
        'schedule.entries.filter',
        args: {
          'entryCount': schedule.entries.length,
          'sourceType': _coarseSourceType(),
        },
        action: (task) async {
          final filtered = currentSources.isEmpty
              ? await _scheduleFilter.filter(schedule)
              : _scheduleFilter.filterWithConfigurations(
                  schedule,
                  currentSources,
                );
          task.setData('filteredEntryCount', filtered.entries.length);
          return filtered;
        },
      );

      if (cacheVersion == _cacheVersion) {
        _cacheWindow(start, end, schedule);
      }

      _debugLog("Filtered schedule has ${schedule.entries.length} entries");

      for (var c in _scheduleUpdatedCallbacks) {
        await c(schedule, start, end);
      }

      final autoKept = origin == ScheduleRefreshOrigin.backgroundPeriodic
          ? const <AutoAppliedTimetableRename>[]
          : List<AutoAppliedTimetableRename>.unmodifiable(
              reconciliation.autoKept,
            );
      if (autoKept.isNotEmpty || pendingRenamesChanged) {
        _notifyRenames(autoKept);
      }

      return updatedSchedule.withSchedule(schedule);
    } on ScheduleQueryFailedException catch (e, trace) {
      _debugLog("Failed to fetch schedule!");
      _debugLog(e.innerException.toString());
      _debugLog('$trace');
      rethrow;
    }
  }

  Future<ScheduleQueryResult> _applyIncompleteRefresh(
    ScheduleQueryResult result,
    DateTime start,
    DateTime end,
    CancellationToken token,
  ) async {
    token.throwIfCancelled();
    final fresh = result.schedule;
    final failed = result.failedSourceIdentities;
    final cached = await getUnfilteredCachedSchedule(start, end);
    if (failed == null) {
      final fallback = cached.entries.isEmpty ? fresh : cached;
      return result.withSchedule(await _scheduleFilter.filter(fallback));
    }

    final fallback = <ScheduleEntry>[];
    final retainedSources = <String>{};
    for (final entry in cached.entries) {
      final id = entry.sourceIdentity;
      if (failed.contains(id)) {
        retainedSources.add(id);
        fallback.add(entry);
      }
    }

    final entries = <ScheduleEntry>[
      for (final entry in fresh.entries)
        if (!retainedSources.contains(entry.sourceIdentity)) entry,
      ...fallback,
    ]..sort((a, b) => a.start.compareTo(b.start));

    return result.withSchedule(
      await _scheduleFilter.filter(fresh.copyWith(entries: entries)),
    );
  }

  void _reportParseErrors(List<ParseError> errors) {
    for (final error in errors) {
      if (!error.shouldReport) continue;
      unawaited(
        reportException(
          StateError('Schedule parse error: ${error.object}'),
          StackTrace.fromString(error.trace),
        ),
      );
    }
  }

  Future<void> _notifyChanges(
    Schedule updatedSchedule,
    ScheduleRefreshOrigin origin, {
    required Schedule previous,
    required List<ScheduleQueryInformation> coverage,
    List<TimetableConfiguration> previousSources = const [],
    List<TimetableConfiguration> currentSources = const [],
    ScheduleRenameReconciliationResult reconciliation =
        const ScheduleRenameReconciliationResult(),
  }) async {
    final resolvedCurrent = currentSources.isEmpty
        ? await _timetables.load()
        : currentSources;
    final oldSources = previousSources.isEmpty
        ? resolvedCurrent
        : previousSources;
    final renamedTitles = <String, String>{
      for (final rename in reconciliation.autoApplied)
        '${rename.sourceIdentity}|${rename.oldTitle}': rename.newTitle,
    };
    var diff = ScheduleDiffCalculator().calculateDiff(
      _scheduleFilter.filterWithConfigurations(previous, oldSources),
      _scheduleFilter.filterWithConfigurations(updatedSchedule, resolvedCurrent),
      renamedTitles: renamedTitles,
    );

    var cleanedDiff = _withoutNewlyQueriedEntries(diff, coverage);

    if (cleanedDiff.didSomethingChange()) {
      for (var c in _scheduleEntryChangedCallbacks) {
        await c(cleanedDiff, origin);
      }
    }
  }

  void addScheduleUpdatedCallback(ScheduleUpdatedCallback callback) {
    _scheduleUpdatedCallbacks.add(callback);
  }

  void removeScheduleUpdatedCallback(ScheduleUpdatedCallback callback) {
    if (_scheduleUpdatedCallbacks.contains(callback))
      _scheduleUpdatedCallbacks.remove(callback);
  }

  void addScheduleEntryChangedCallback(ScheduleEntryChangedCallback callback) {
    _scheduleEntryChangedCallbacks.add(callback);
  }

  void addRenamesCallback(ScheduleRenamesCallback cb) =>
      _renamesCallbacks.add(cb);

  void removeRenamesCallback(ScheduleRenamesCallback cb) =>
      _renamesCallbacks.remove(cb);

  Future<List<PendingTimetableRename>> loadPendingRenames() =>
      _timetables.loadPendingRenames();

  Future<void> acceptPendingRename(PendingTimetableRename rename) async {
    await _scheduleSource.applyRenameMutation(
      () => _timetables.acceptPendingRename(rename),
    );
    _notifyRenames();
  }

  Future<void> dismissPendingRename(PendingTimetableRename rename) async {
    await _timetables.dismissPendingRename(rename);
    _notifyRenames();
  }

  Future<void> revertAutoKeptRenames(
    List<AutoAppliedTimetableRename> renames,
  ) async {
    if (renames.isEmpty) return;
    await _scheduleSource.applyRenameMutation(
      () => _timetables.revertAutoKeptRenames(renames),
    );
    _notifyRenames();
  }

  void _notifyRenames([
    List<AutoAppliedTimetableRename> autoKept = const [],
  ]) {
    for (final cb in List<ScheduleRenamesCallback>.from(_renamesCallbacks)) {
      cb(autoKept);
    }
  }

  ScheduleDiff _withoutNewlyQueriedEntries(
    ScheduleDiff diff,
    List<ScheduleQueryInformation> queryInformation,
  ) {
    var cleanedAddedEntries = <ScheduleEntry>[];

    for (var addedEntry in diff.addedEntries) {
      if (queryInformation.any(
        (i) =>
            addedEntry.end.isAfter(i.start) && addedEntry.start.isBefore(i.end),
      )) {
        cleanedAddedEntries.add(addedEntry);
      }
    }

    return ScheduleDiff(
      addedEntries: cleanedAddedEntries,
      removedEntries: diff.removedEntries,
      updatedEntries: diff.updatedEntries,
    );
  }

  void invalidateScheduleCache() {
    _cacheVersion++;
    _cachedSchedulesByWindow.clear();
  }

  void _invalidateRefreshedWindows(
    DateTime start,
    DateTime end,
    Iterable<ScheduleEntry> affected,
  ) {
    _cacheVersion++;
    var lower = start.millisecondsSinceEpoch;
    var upper = end.millisecondsSinceEpoch;
    for (final entry in affected) {
      final entryStart = entry.start.millisecondsSinceEpoch;
      final entryEnd = entry.end.millisecondsSinceEpoch;
      if (entryStart < lower) lower = entryStart;
      if (entryEnd > upper) upper = entryEnd;
    }
    _cachedSchedulesByWindow.removeWhere(
      (window, _) => window.end > lower && window.start < upper,
    );
  }

  void _cacheWindow(DateTime start, DateTime end, Schedule schedule) {
    final cacheKey = _windowKey(start, end);
    _cachedSchedulesByWindow.remove(cacheKey);
    _cachedSchedulesByWindow[cacheKey] = schedule;

    while (_cachedSchedulesByWindow.length > _maxCachedWindows) {
      _cachedSchedulesByWindow.remove(_cachedSchedulesByWindow.keys.first);
    }
  }

  ({int start, int end}) _windowKey(DateTime start, DateTime end) =>
      (start: start.millisecondsSinceEpoch, end: end.millisecondsSinceEpoch);

  void _debugLog(String message) {
    if (!kDebugMode) return;
    developer.log(message, name: 'schedule_provider');
  }

  String _coarseSourceType() =>
      switch (_scheduleSource.currentScheduleSourceType) {
        ScheduleSourceType.Rapla => 'rapla',
        ScheduleSourceType.Ical => 'ical',
        ScheduleSourceType.Dualis || ScheduleSourceType.None => 'unknown',
      };
}
