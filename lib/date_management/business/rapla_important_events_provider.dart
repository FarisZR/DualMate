import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/date_management/business/important_event_ordering.dart';
import 'package:dualmate/date_management/model/important_event.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';

class RaplaImportantEventsProvider {
  final ScheduleProvider _scheduleProvider;
  final ScheduleSourceProvider _scheduleSourceProvider;

  RaplaImportantEventsProvider(
    this._scheduleProvider,
    this._scheduleSourceProvider,
  );

  Future<List<ImportantEvent>> getCachedImportantEvents(
    DateTime start,
    DateTime end,
  ) async {
    var schedule = await _scheduleProvider.getCachedSchedule(start, end);
    return _buildImportantEvents(schedule);
  }

  Future<ScheduleQueryResult?> refreshImportantEvents(
    DateTime start,
    DateTime end,
    CancellationToken cancellationToken,
  ) async {
    if (!await _ensureRaplaSource()) {
      return null;
    }

    try {
      var updatedSchedule = await _scheduleProvider.getUpdatedSchedule(
        start,
        end,
        cancellationToken,
        origin: ScheduleRefreshOrigin.foregroundMaintenance,
      );
      return updatedSchedule;
    } on OperationCancelledException {
      return null;
    } on ScheduleQueryFailedException {
      return null;
    }
  }

  Future<bool> _ensureRaplaSource() async {
    if (!_scheduleSourceProvider.didSetupCorrectly()) {
      await _scheduleSourceProvider.setupScheduleSource();
    }
    return _scheduleSourceProvider.didSetupCorrectly();
  }

  static List<ScheduleEntry> filterImportantEntries(Schedule schedule) {
    final seen = <Object>{};
    return schedule.entries
        .where(
          (entry) =>
              _isImportantEntry(entry) &&
              seen.add((
                entry.sourceIdentity,
                entry.title,
                entry.type,
                entry.start,
                entry.end,
                entry.professor,
              )),
        )
        .toList(growable: false);
  }

  static bool _isImportantEntry(ScheduleEntry entry) {
    return entry.type == ScheduleEntryType.Exam ||
        entry.type == ScheduleEntryType.PublicHoliday ||
        entry.type == ScheduleEntryType.SpecialEvent;
  }

  /// Joins entries of one timetable, title and type that fall on consecutive
  /// calendar days into a single event. Exams always stay separate.
  static List<ImportantEvent> mergeImportantEntries(
    List<ScheduleEntry> entries,
  ) {
    final groups = <Object, List<ScheduleEntry>>{};
    for (final entry in entries) {
      groups
          .putIfAbsent((
            entry.sourceIdentity,
            entry.title,
            entry.type,
          ), () => [])
          .add(entry);
    }

    final merged = <ImportantEvent>[];
    for (final group in groups.values) {
      group.sort(_compareEntries);
      if (group.first.type == ScheduleEntryType.Exam) {
        merged.addAll(group.map((entry) => _toEvent(entry, entry.end)));
        continue;
      }

      var first = group.first;
      var end = first.end;
      var lastDay = toStartOfDay(first.start);
      for (final entry in group.skip(1)) {
        final day = toStartOfDay(entry.start);
        if (isAtSameDay(day, tomorrow(lastDay))) {
          lastDay = day;
          if (entry.end.isAfter(end)) end = entry.end;
          continue;
        }
        merged.add(_toEvent(first, end));
        first = entry;
        end = entry.end;
        lastDay = day;
      }
      merged.add(_toEvent(first, end));
    }

    return sortImportantEvents(merged);
  }

  static int _compareEntries(ScheduleEntry a, ScheduleEntry b) {
    var comparison = a.start.compareTo(b.start);
    if (comparison != 0) return comparison;
    comparison = a.end.compareTo(b.end);
    if (comparison != 0) return comparison;
    return a.professor.compareTo(b.professor);
  }

  static ImportantEvent _toEvent(ScheduleEntry entry, DateTime end) {
    return ImportantEvent(
      title: entry.title,
      start: entry.start,
      end: end,
      professor: entry.professor,
      details: entry.details,
      room: entry.room,
      type: entry.type,
      sourceIdentity: entry.sourceIdentity,
    );
  }

  List<ImportantEvent> _buildImportantEvents(Schedule schedule) {
    var importantEntries = filterImportantEntries(schedule);
    return mergeImportantEntries(importantEntries);
  }
}
