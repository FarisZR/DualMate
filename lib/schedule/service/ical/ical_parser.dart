import 'dart:math';

import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
// The parser isolate only needs zone transitions near the years timetables use.
import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

part 'ical_content.dart';
part 'ical_event.dart';
part 'ical_recurrence.dart';
part 'ical_time.dart';

/// Reads iCalendar events and expands recurring classes within [from, to).
class IcalParser {
  ScheduleQueryResult parseIcal(
    String icalData, {
    required DateTime from,
    required DateTime to,
  }) {
    final errors = <ParseError>[];
    final feed = _readCalendar(icalData);
    if (!feed.complete) {
      errors.add(
        ParseError.missingRange(
          'Missing or incomplete iCalendar',
          StackTrace.current,
        ),
      );
    }
    final entries = <ScheduleEntry>[];
    for (final calendar in feed.calendars) {
      final zones = _readFeedZones(calendar);
      final groups = _EventGroups.of(
        calendar
            .components('VEVENT')
            .map((event) => _IcalEvent.read(event, zones, errors))
            .whereType<_IcalEvent>(),
        errors,
      );
      _addCalendarEntries(entries, groups, from, to, errors);
    }
    entries.sort((a, b) => a.start.compareTo(b.start));
    return ScheduleQueryResult(Schedule.fromList(entries), errors);
  }

  void _addCalendarEntries(
    List<ScheduleEntry> entries,
    _EventGroups groups,
    DateTime from,
    DateTime to,
    List<ParseError> errors,
  ) {
    void addEntries(_IcalEvent event, _IcalTime start) {
      final spans = event.spansAt(start, from: from, to: to);
      entries.addAll(spans.map((span) => event.toEntry(span.start, span.end)));
    }

    for (final event in groups.singles) {
      if (!event.isCancelled) addEntries(event, event.start);
    }
    for (final master in groups.masters) {
      if (master.isCancelled) continue;
      final excluded = {
        for (final date in master.exdates) date.recurrenceKey,
        for (final override
            in groups.overrides[master.uid] ?? const <_IcalEvent>[])
          override.recurrenceId!.recurrenceKey,
      };
      final starts = {
        for (final start in _ruleStarts(master, from, to, errors, excluded))
          start.recurrenceKey: start,
      };
      for (final date in master.rdates) {
        starts.putIfAbsent(date.recurrenceKey, () => date);
      }
      for (final MapEntry(:key, value: start) in starts.entries) {
        if (!excluded.contains(key)) {
          addEntries(master, start);
        }
      }
    }
    for (final override in groups.overrides.values.expand((list) => list)) {
      if (!override.isCancelled) addEntries(override, override.start);
    }
  }
}

class _EventGroups {
  final singles = <_IcalEvent>[];
  final masters = <_IcalEvent>[];
  final overrides = <String, List<_IcalEvent>>{};

  _EventGroups.of(Iterable<_IcalEvent> events, List<ParseError> errors) {
    final recurringUids = <String>{};
    for (final event in events) {
      final uid = event.uid;
      if (event.recurrenceId != null && uid != null && uid.isNotEmpty) {
        overrides.putIfAbsent(uid, () => []).add(event);
      } else if (event.hasRecurrenceSet) {
        final problem = uid == null || uid.isEmpty
            ? 'Missing UID for recurring event'
            : recurringUids.add(uid)
            ? null
            : 'Duplicate recurring event UID';
        if (problem != null) {
          errors.add(ParseError.missingRange(problem, StackTrace.current));
        }
        masters.add(event);
      } else {
        singles.add(event);
      }
    }
  }
}
