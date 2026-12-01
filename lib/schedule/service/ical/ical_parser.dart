import 'dart:math';

import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
// The 10-year database is a fraction of the full one to decode in each
// parser isolate and covers any realistic timetable.
import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

///
/// Parses an iCalendar (RFC 5545) feed into schedule entries.
///
/// Supports date-only (all-day) events, UTC and `TZID` times, `DURATION`,
/// recurring events (`RRULE` with `RDATE`, `EXDATE` and `RECURRENCE-ID`
/// overrides) and folded or escaped text. Recurring events are expanded within
/// the optional `[from, to)` range. Events that cannot be fully interpreted
/// are kept as far as possible and reported as [ParseError]s.
///
class IcalParser {
  /// All-day events are shown across the usual teaching day, like Rapla shows
  /// holidays, so the time grid stays readable.
  static const int allDayStartHour = 8;
  static const int allDayEndHour = 18;

  static const int _maxOccurrencesPerEvent = 2000;
  static const int _maxPeriodsPerEvent = 5000;

  /// Without a requested range, open-ended rules expand this far ahead.
  static const Duration _defaultExpansionHorizon = Duration(days: 2 * 366);

  ScheduleQueryResult parseIcal(
    String icalData, {
    DateTime? from,
    DateTime? to,
  }) {
    final errors = <ParseError>[];
    final groups = _FeedZones.within(
      _FeedZones.read(icalData),
      () => _EventGroups.of(_readEvents(icalData, errors)),
    );

    final entries = <ScheduleEntry>[];
    for (final event in groups.singles) {
      if (!event.isCancelled) _addEntries(entries, event, event.start!);
    }
    for (final master in groups.masters.values) {
      _addSeries(
        entries,
        master,
        groups.overridesFor(master),
        from,
        to,
        errors,
      );
    }
    for (final override in groups.overrides.values.expand((list) => list)) {
      if (!override.isCancelled) {
        _addEntries(entries, override, override.start!);
      }
    }

    if (from != null && to != null) {
      // Half-open [from, to): keep everything that overlaps the window.
      entries.retainWhere((e) => e.end.isAfter(from) && e.start.isBefore(to));
    }
    entries.sort((a, b) => a.start.compareTo(b.start));
    return ScheduleQueryResult(Schedule.fromList(entries), errors);
  }

  /// Adds every occurrence of a recurring [master] that no override replaces
  /// or cancels; replacements are added on their own.
  void _addSeries(
    List<ScheduleEntry> entries,
    _IcalEvent master,
    List<_IcalEvent> overrides,
    DateTime? from,
    DateTime? to,
    List<ParseError> errors,
  ) {
    final instances = _expand(master, from, to, errors);
    if (master.isCancelled) return;
    final overridden = {
      for (final override in overrides) override.recurrenceId!.instantMillis,
    };
    for (final start in instances) {
      if (!overridden.contains(start.instantMillis)) {
        _addEntries(entries, master, start);
      }
    }
  }

  List<_IcalEvent> _readEvents(String icalData, List<ParseError> errors) {
    // RFC 5545 3.1: a line break followed by a space or tab continues a line.
    final unfolded = icalData.replaceAll(RegExp(r'\r?\n[ \t]'), '');
    final lines = unfolded.split(RegExp(r'\r?\n'));

    final events = <_IcalEvent>[];
    List<_IcalProperty>? current;
    var nestedDepth = 0;

    for (final line in lines) {
      if (line.isEmpty) continue;
      final upper = line.toUpperCase();
      if (upper == 'BEGIN:VEVENT') {
        current = <_IcalProperty>[];
        nestedDepth = 0;
        continue;
      }
      if (current == null) continue;
      if (upper == 'END:VEVENT') {
        final event = _IcalEvent.fromProperties(current, errors);
        if (event != null) events.add(event);
        current = null;
        continue;
      }
      // Skip nested components such as VALARM.
      if (upper.startsWith('BEGIN:')) {
        nestedDepth++;
        continue;
      }
      if (upper.startsWith('END:')) {
        if (nestedDepth > 0) nestedDepth--;
        continue;
      }
      if (nestedDepth > 0) continue;
      final property = _IcalProperty.parse(line);
      if (property != null) current.add(property);
    }
    return events;
  }

  void _addEntries(
    List<ScheduleEntry> entries,
    _IcalEvent event,
    _IcalTime start,
  ) {
    if (start.isDate) {
      final days = event.allDayLengthInDays;
      for (var day = 0; day < days; day++) {
        final date = DateTime(start.year, start.month, start.day + day);
        entries.add(
          event.toEntry(
            DateTime(date.year, date.month, date.day, allDayStartHour),
            DateTime(date.year, date.month, date.day, allDayEndHour),
          ),
        );
      }
      return;
    }

    final startInstant = start.toLocal();
    final end = event.endFor(start);
    if (end == null) return;
    entries.add(event.toEntry(startInstant, end));
  }

  List<_IcalTime> _expand(
    _IcalEvent event,
    DateTime? from,
    DateTime? to,
    List<ParseError> errors,
  ) {
    final start = event.start!;
    final rule = event.rrule;
    final instances = <_IcalTime>[start];
    final duration = event.durationFor(start);

    if (rule != null) {
      final parsed = _RecurrenceRule.parse(rule);
      if (parsed == null) {
        // The occurrences in this range are unknown, so the import is
        // incomplete: it must not replace cached classes.
        errors.add(
          ParseError.missingRange(
            'Unsupported recurrence rule for ${event.summary}: $rule',
            StackTrace.current,
          ),
        );
      } else {
        final horizonEnd = to ?? start.toLocal().add(_defaultExpansionHorizon);
        final rangeStart = from?.subtract(duration);
        final expansion = parsed.expand(
          start,
          rangeStart: rangeStart,
          rangeEnd: horizonEnd,
        );
        instances
          ..clear()
          ..addAll(expansion.instances);
        if (!expansion.covered) {
          errors.add(
            ParseError.missingRange(
              'Recurrence of ${event.summary} exceeds the expansion limit',
              StackTrace.current,
            ),
          );
        }
      }
    }

    for (final rdate in event.rdates) {
      if (!instances.any((i) => i.instantMillis == rdate.instantMillis)) {
        instances.add(rdate);
      }
    }
    final excluded = {for (final e in event.exdates) e.instantMillis};
    instances.removeWhere((i) => excluded.contains(i.instantMillis));
    return instances;
  }
}

/// Events split into one-off events, recurring series (by UID) and the
/// `RECURRENCE-ID` overrides of those series.
class _EventGroups {
  final List<_IcalEvent> singles = [];
  final Map<String, _IcalEvent> masters = {};
  final Map<String, List<_IcalEvent>> overrides = {};

  _EventGroups.of(List<_IcalEvent> events) {
    for (final event in events) {
      final uid = event.uid;
      if (event.recurrenceId != null && uid != null) {
        overrides.putIfAbsent(uid, () => []).add(event);
      } else if (uid != null && event.isRecurring) {
        masters[uid] = event;
      } else {
        singles.add(event);
      }
    }
  }

  List<_IcalEvent> overridesFor(_IcalEvent master) =>
      overrides[master.uid] ?? const [];
}

class _IcalProperty {
  final String name;
  final Map<String, String> params;
  final String value;

  _IcalProperty(this.name, this.params, this.value);

  static _IcalProperty? parse(String line) {
    var inQuotes = false;
    var colon = -1;
    for (var i = 0; i < line.length; i++) {
      final char = line[i];
      if (char == '"') inQuotes = !inQuotes;
      if (char == ':' && !inQuotes) {
        colon = i;
        break;
      }
    }
    if (colon <= 0) return null;

    final head = line.substring(0, colon);
    final value = line.substring(colon + 1);
    final parts = _splitOutsideQuotes(head, ';');
    final params = <String, String>{};
    for (final part in parts.skip(1)) {
      final eq = part.indexOf('=');
      if (eq <= 0) continue;
      var paramValue = part.substring(eq + 1);
      if (paramValue.length >= 2 &&
          paramValue.startsWith('"') &&
          paramValue.endsWith('"')) {
        paramValue = paramValue.substring(1, paramValue.length - 1);
      }
      params[part.substring(0, eq).toUpperCase()] = paramValue;
    }
    return _IcalProperty(parts.first.trim().toUpperCase(), params, value);
  }

  static List<String> _splitOutsideQuotes(String input, String separator) {
    final parts = <String>[];
    final buffer = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < input.length; i++) {
      final char = input[i];
      if (char == '"') inQuotes = !inQuotes;
      if (char == separator && !inQuotes) {
        parts.add(buffer.toString());
        buffer.clear();
      } else {
        buffer.write(char);
      }
    }
    parts.add(buffer.toString());
    return parts;
  }

  String get text => value.replaceAllMapped(RegExp(r'\\([nN,;\\])'), (match) {
    final escaped = match.group(1)!;
    return escaped == 'n' || escaped == 'N' ? '\n' : escaped;
  }).trim();
}

/// Property lookups for one VEVENT.
class _EventProperties {
  final List<_IcalProperty> _properties;

  /// An RDATE or EXDATE value could not be read, e.g. a PERIOD (start/end).
  bool hasUnreadableTimes = false;

  _EventProperties(this._properties);

  _IcalProperty? first(String name) {
    for (final property in _properties) {
      if (property.name == name) return property;
    }
    return null;
  }

  String text(String name) => first(name)?.text ?? '';

  _IcalTime? time(String name) {
    final property = first(name);
    return property == null
        ? null
        : _IcalTime.parse(property.value, property.params);
  }

  List<_IcalTime> times(String name) {
    final times = <_IcalTime>[];
    for (final property in _properties.where((p) => p.name == name)) {
      for (final value in property.value.split(',')) {
        final time = _IcalTime.parse(value, property.params);
        if (time == null) {
          // Never drop a listed date silently.
          hasUnreadableTimes = true;
        } else {
          times.add(time);
        }
      }
    }
    return times;
  }
}

class _IcalEvent {
  final String? uid;
  final String summary;
  final String location;
  final String description;
  final _IcalTime? start;
  final _IcalTime? end;
  final _IcalDuration? duration;
  final String? rrule;
  final List<_IcalTime> rdates;
  final List<_IcalTime> exdates;
  final _IcalTime? recurrenceId;
  final bool isCancelled;

  bool get isRecurring => rrule != null || rdates.isNotEmpty;

  _IcalEvent({
    required this.uid,
    required this.summary,
    required this.location,
    required this.description,
    required this.start,
    required this.end,
    required this.duration,
    required this.rrule,
    required this.rdates,
    required this.exdates,
    required this.recurrenceId,
    required this.isCancelled,
  });

  static _IcalEvent? fromProperties(
    List<_IcalProperty> properties,
    List<ParseError> errors,
  ) {
    final props = _EventProperties(properties);
    final summary = props.text('SUMMARY');
    final start = props.time('DTSTART');
    if (start == null) {
      errors.add(
        ParseError(
          'Event "$summary" has no readable start '
          '(${props.first('DTSTART')?.value ?? 'missing'})',
          StackTrace.current,
        ),
      );
      return null;
    }

    final durationProperty = props.first('DURATION');
    final event = _IcalEvent(
      uid: props.first('UID')?.value.trim(),
      summary: summary,
      location: props.text('LOCATION'),
      description: props.text('DESCRIPTION'),
      start: start,
      end: props.time('DTEND'),
      duration: durationProperty == null
          ? null
          : _parseDuration(durationProperty.value),
      rrule: props.first('RRULE')?.value.trim(),
      rdates: props.times('RDATE'),
      exdates: props.times('EXDATE'),
      recurrenceId: props.time('RECURRENCE-ID'),
      isCancelled:
          props.first('STATUS')?.value.trim().toUpperCase() == 'CANCELLED',
    );
    final problem = event._incompleteReason(
      unreadableTimes: props.hasUnreadableTimes,
      range: props.first('RECURRENCE-ID')?.params['RANGE'],
    );
    if (problem != null) {
      // The occurrences this event affects are unknown, so the import must
      // not replace cached classes.
      errors.add(ParseError.missingRange(problem, StackTrace.current));
    }
    return event;
  }

  String? _incompleteReason({
    required bool unreadableTimes,
    required String? range,
  }) {
    if (unreadableTimes) {
      return 'Unreadable RDATE/EXDATE in "$summary"';
    }
    if (range != null && range.toUpperCase() == 'THISANDFUTURE') {
      return 'RANGE=THISANDFUTURE override in "$summary" is not supported';
    }
    final unresolved = [
      start,
      end,
      recurrenceId,
      ...rdates,
      ...exdates,
    ].map((time) => time?.unresolvedZone).whereType<String>();
    if (unresolved.isNotEmpty) {
      return 'Unknown time zone ${unresolved.first} in "$summary"';
    }
    return null;
  }

  /// Approximate length of the original event, used to widen the expansion
  /// window and for all-day spans.
  Duration durationFor(_IcalTime instanceStart) {
    final explicit = duration;
    if (explicit != null) return explicit.approximate;
    final originalStart = start!;
    final originalEnd = end;
    if (originalEnd == null) {
      return originalStart.isDate ? const Duration(days: 1) : Duration.zero;
    }
    if (originalStart.isDate || originalEnd.isDate) {
      return Duration(
        days: originalEnd.wallDate.difference(originalStart.wallDate).inDays,
      );
    }
    return originalEnd.toLocal().difference(originalStart.toLocal());
  }

  DateTime? endFor(_IcalTime instanceStart) {
    if (end == null && duration == null) return null;
    final explicit = duration;
    final startInstant = instanceStart.toLocal();
    final DateTime endInstant;
    if (explicit != null) {
      endInstant = explicit.endFrom(instanceStart);
    } else if (identical(instanceStart, start)) {
      endInstant = end!.toLocal();
    } else {
      endInstant = startInstant.add(durationFor(instanceStart));
    }
    return endInstant.isAfter(startInstant) ? endInstant : null;
  }

  int get allDayLengthInDays {
    final days = durationFor(start!).inDays;
    return days < 1 ? 1 : days;
  }

  ScheduleEntry toEntry(DateTime start, DateTime end) => ScheduleEntry(
    start: start,
    end: end,
    room: location,
    title: summary,
    type: ScheduleEntryType.Class,
    details: description,
    professor: '',
  );
}

_IcalDuration? _parseDuration(String value) {
  final match = RegExp(
    r'^([+-])?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$',
  ).firstMatch(value.trim().toUpperCase());
  if (match == null) return null;
  int part(int group) => int.tryParse(match.group(group) ?? '') ?? 0;
  final sign = match.group(1) == '-' ? -1 : 1;
  return _IcalDuration(
    days: sign * (part(2) * 7 + part(3)),
    time: Duration(hours: part(4), minutes: part(5), seconds: part(6)) * sign,
  );
}

/// RFC 5545 durations: days and weeks are calendar days in the event's zone
/// (P1D across a DST change is still "same time tomorrow"), while hours,
/// minutes and seconds are elapsed time (PT24H is exactly 24 hours).
class _IcalDuration {
  final int days;
  final Duration time;

  const _IcalDuration({required this.days, required this.time});

  Duration get approximate => Duration(days: days) + time;

  DateTime endFrom(_IcalTime start) =>
      start.withWall(start.wall.add(Duration(days: days))).toLocal().add(time);
}

enum _ZoneKind { floating, utc, named, fixed }

/// Time zones a feed defines in its own `VTIMEZONE` components, for TZIDs the
/// time zone database does not know (custom names, Outlook names).
class _FeedZones {
  static Map<String, _FeedZone> _current = const {};

  /// Runs [parse] with [zones] available to every `TZID` lookup.
  static T within<T>(Map<String, _FeedZone> zones, T Function() parse) {
    final previous = _current;
    _current = zones;
    try {
      return parse();
    } finally {
      _current = previous;
    }
  }

  static _FeedZone? lookup(String tzid) => _current[tzid];

  static Map<String, _FeedZone> read(String icalData) {
    final zones = <String, _FeedZone>{};
    final blocks = RegExp(
      r'BEGIN:VTIMEZONE(.*?)END:VTIMEZONE',
      dotAll: true,
    ).allMatches(icalData);
    for (final block in blocks) {
      final body = block.group(1)!;
      final tzid = _value(body, 'TZID');
      if (tzid == null) continue;
      final zone = _FeedZone.from(body);
      if (zone != null) zones[tzid] = zone;
    }
    return zones;
  }

  static String? _value(String body, String name) => RegExp(
    '^$name(?:;[^:]*)?:(.*?)\r?\$',
    multiLine: true,
  ).firstMatch(body)?.group(1)?.trim();
}

/// A feed-defined zone: an IANA location it names (`X-LIC-LOCATION`), or a
/// fixed offset when the zone has no daylight saving rules.
class _FeedZone {
  final String? location;
  final Duration? fixedOffset;

  const _FeedZone({this.location, this.fixedOffset});

  static _FeedZone? from(String body) {
    final location = _FeedZones._value(body, 'X-LIC-LOCATION');
    if (location != null) return _FeedZone(location: location);
    if (body.contains('BEGIN:DAYLIGHT')) return null;
    final offset = _parseOffset(_FeedZones._value(body, 'TZOFFSETTO'));
    return offset == null ? null : _FeedZone(fixedOffset: offset);
  }

  static Duration? _parseOffset(String? value) {
    final match = RegExp(r'^([+-])(\d{2})(\d{2})(\d{2})?$')
        .firstMatch(value ?? '');
    if (match == null) return null;
    final offset = Duration(
      hours: int.parse(match.group(2)!),
      minutes: int.parse(match.group(3)!),
      seconds: int.tryParse(match.group(4) ?? '') ?? 0,
    );
    return match.group(1) == '-' ? -offset : offset;
  }
}

/// A DATE or DATE-TIME value with its wall-clock fields and zone.
///
/// Recurrences are computed on the wall clock (in [wall], stored as UTC only to
/// avoid DST arithmetic) and converted to an instant afterwards, so a weekly
/// 09:00 class in `Europe/Berlin` stays at 09:00 across DST changes.
class _IcalTime {
  final DateTime wall;
  final bool isDate;
  final _ZoneKind zone;
  final tz.Location? location;
  final Duration? fixedOffset;

  /// A `TZID` that neither the database nor the feed could resolve; the time
  /// is read as floating and the import reported incomplete.
  final String? unresolvedZone;

  _IcalTime(
    this.wall, {
    required this.isDate,
    required this.zone,
    this.location,
    this.fixedOffset,
    this.unresolvedZone,
  });

  int get year => wall.year;
  int get month => wall.month;
  int get day => wall.day;

  DateTime get wallDate => DateTime.utc(wall.year, wall.month, wall.day);

  _IcalTime withWall(DateTime nextWall) => _IcalTime(
    nextWall,
    isDate: isDate,
    zone: zone,
    location: location,
    fixedOffset: fixedOffset,
    unresolvedZone: unresolvedZone,
  );

  static final RegExp _pattern = RegExp(
    r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(Z)?)?$',
  );

  static _IcalTime? parse(String value, Map<String, String> params) {
    final match = _pattern.firstMatch(value.trim().toUpperCase());
    if (match == null) return null;
    int part(int group) => int.parse(match.group(group)!);

    final isDate = match.group(4) == null;
    final wall = isDate
        ? DateTime.utc(part(1), part(2), part(3))
        : DateTime.utc(part(1), part(2), part(3), part(4), part(5), part(6));
    if (isDate) {
      return _IcalTime(wall, isDate: true, zone: _ZoneKind.floating);
    }
    if (match.group(7) == 'Z') {
      return _IcalTime(wall, isDate: false, zone: _ZoneKind.utc);
    }
    return _zoned(wall, params['TZID']);
  }

  static _IcalTime _zoned(DateTime wall, String? tzid) {
    if (tzid == null || tzid.isEmpty) {
      return _IcalTime(wall, isDate: false, zone: _ZoneKind.floating);
    }
    final feedZone = _FeedZones.lookup(tzid);
    final location =
        _resolveLocation(tzid) ?? _resolveLocation(feedZone?.location);
    if (location != null) {
      return _IcalTime(
        wall,
        isDate: false,
        zone: _ZoneKind.named,
        location: location,
      );
    }
    if (feedZone?.fixedOffset != null) {
      return _IcalTime(
        wall,
        isDate: false,
        zone: _ZoneKind.fixed,
        fixedOffset: feedZone!.fixedOffset,
      );
    }
    return _IcalTime(
      wall,
      isDate: false,
      zone: _ZoneKind.floating,
      unresolvedZone: tzid,
    );
  }

  static tz.Location? _resolveLocation(String? tzid) {
    if (tzid == null || tzid.isEmpty) return null;
    try {
      // Feeds are parsed on a background isolate, which has its own copy of
      // the time zone database.
      if (!tz.timeZoneDatabase.isInitialized) {
        tz_data.initializeTimeZones();
      }
      final name = tzid.startsWith('/') ? tzid.substring(1) : tzid;
      return tz.getLocation(_windowsZoneNames[name] ?? name);
    } catch (_) {
      return null;
    }
  }

  /// Zone names Outlook and Exchange use for German-speaking campuses.
  static const Map<String, String> _windowsZoneNames = {
    'W. Europe Standard Time': 'Europe/Berlin',
    'Central Europe Standard Time': 'Europe/Budapest',
    'Romance Standard Time': 'Europe/Paris',
    'GMT Standard Time': 'Europe/London',
    'UTC': 'UTC',
  };

  DateTime toLocal() {
    switch (zone) {
      case _ZoneKind.utc:
        return wall.toLocal();
      case _ZoneKind.named:
        final zoned = tz.TZDateTime(
          location!,
          wall.year,
          wall.month,
          wall.day,
          wall.hour,
          wall.minute,
          wall.second,
        );
        return DateTime.fromMillisecondsSinceEpoch(
          zoned.millisecondsSinceEpoch,
        );
      case _ZoneKind.fixed:
        return wall.subtract(fixedOffset!).toLocal();
      case _ZoneKind.floating:
        return DateTime(
          wall.year,
          wall.month,
          wall.day,
          wall.hour,
          wall.minute,
          wall.second,
        );
    }
  }

  int get instantMillis => isDate
      ? DateTime(year, month, day).millisecondsSinceEpoch
      : toLocal().millisecondsSinceEpoch;
}

class _RecurrenceRule {
  static const Map<String, int> _weekdays = {
    'MO': DateTime.monday,
    'TU': DateTime.tuesday,
    'WE': DateTime.wednesday,
    'TH': DateTime.thursday,
    'FR': DateTime.friday,
    'SA': DateTime.saturday,
    'SU': DateTime.sunday,
  };
  static const Set<String> _supportedParts = {
    'FREQ',
    'INTERVAL',
    'COUNT',
    'UNTIL',
    'BYDAY',
    'BYMONTHDAY',
    'BYMONTH',
    'BYSETPOS',
    'WKST',
  };

  final String frequency;
  final int interval;
  final int? count;
  final _IcalTime? until;
  final List<({int? ordinal, int weekday})> byDay;
  final List<int> byMonthDay;
  final List<int> byMonth;
  final List<int> bySetPos;
  final int weekStart;

  _RecurrenceRule({
    required this.frequency,
    required this.interval,
    required this.count,
    required this.until,
    required this.byDay,
    required this.byMonthDay,
    required this.byMonth,
    required this.bySetPos,
    required this.weekStart,
  });

  /// Returns null for a rule this parser cannot expand faithfully.
  static _RecurrenceRule? parse(String rule) {
    try {
      return _fromParts(_splitParts(rule));
    } on FormatException {
      return null;
    }
  }

  static Map<String, String> _splitParts(String rule) {
    final parts = <String, String>{};
    for (final part in rule.split(';')) {
      final eq = part.indexOf('=');
      if (eq <= 0) continue;
      final key = part.substring(0, eq).trim().toUpperCase();
      if (!_supportedParts.contains(key)) {
        throw FormatException('Unsupported rule part $key');
      }
      parts[key] = part.substring(eq + 1).trim().toUpperCase();
    }
    return parts;
  }

  static _RecurrenceRule _fromParts(Map<String, String> parts) {
    final frequency = parts['FREQ'];
    if (frequency == null ||
        !const {'DAILY', 'WEEKLY', 'MONTHLY', 'YEARLY'}.contains(frequency)) {
      throw FormatException('Unsupported FREQ $frequency');
    }
    final bySetPos = _numbers(parts['BYSETPOS']);
    // BYSETPOS picks from the set of a period; DAILY periods have one day.
    if (bySetPos.isNotEmpty && frequency == 'DAILY') {
      throw const FormatException('BYSETPOS with DAILY');
    }
    return _RecurrenceRule(
      frequency: frequency,
      interval: _positive(parts['INTERVAL'] ?? '1'),
      count: parts['COUNT'] == null ? null : _positive(parts['COUNT']!),
      until: parts['UNTIL'] == null ? null : _until(parts['UNTIL']!),
      byDay: _byDay(parts['BYDAY'], frequency),
      byMonthDay: _numbers(parts['BYMONTHDAY']),
      byMonth: _numbers(parts['BYMONTH']),
      bySetPos: bySetPos,
      weekStart: _weekday(parts['WKST'] ?? 'MO'),
    );
  }

  static int _positive(String raw) {
    final value = int.tryParse(raw);
    if (value == null || value < 1) throw FormatException('Not positive: $raw');
    return value;
  }

  static _IcalTime _until(String raw) =>
      _IcalTime.parse(raw, const {}) ?? (throw FormatException('UNTIL $raw'));

  static int _weekday(String code) =>
      _weekdays[code] ?? (throw FormatException('Weekday $code'));

  static List<int> _numbers(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    return [
      for (final value in raw.split(','))
        switch (int.tryParse(value)) {
          null || 0 => throw FormatException('Number $value'),
          final number => number,
        },
    ];
  }

  static final RegExp _byDayPattern = RegExp(
    r'^([+-]?\d{1,2})?(MO|TU|WE|TH|FR|SA|SU)$',
  );

  static List<({int? ordinal, int weekday})> _byDay(
    String? raw,
    String frequency,
  ) {
    final byDay = <({int? ordinal, int weekday})>[];
    for (final value in (raw ?? '').split(',')) {
      if (value.isEmpty) continue;
      final match = _byDayPattern.firstMatch(value);
      if (match == null) throw FormatException('BYDAY $value');
      final ordinal = match.group(1) == null
          ? null
          : int.parse(match.group(1)!);
      // Ordinals are only expanded within months.
      if (ordinal != null && frequency != 'MONTHLY') {
        throw FormatException('BYDAY ordinal with $frequency');
      }
      byDay.add((ordinal: ordinal, weekday: _weekday(match.group(2)!)));
    }
    return byDay;
  }

  ({List<_IcalTime> instances, bool covered}) expand(
    _IcalTime start, {
    required DateTime? rangeStart,
    required DateTime rangeEnd,
  }) {
    final emitter = _Emitter(this, start, rangeStart, rangeEnd);
    // DTSTART is always the first instance.
    if (!emitter.emit(start)) {
      return (instances: emitter.results, covered: !emitter.capped);
    }

    final wall = start.wall;
    final startMillis = start.instantMillis;
    final firstPeriod = _firstPeriodNear(start, rangeStart);
    for (
      var period = firstPeriod;
      period < firstPeriod + IcalParser._maxPeriodsPerEvent;
      period++
    ) {
      final candidates = _applySetPositions(
        _candidatesForPeriod(wall, period * interval),
      );
      for (final candidate in candidates) {
        final instance = start.withWall(candidate);
        if (instance.instantMillis <= startMillis) continue;
        if (!emitter.emit(instance)) {
          return (instances: emitter.results, covered: !emitter.capped);
        }
      }
    }
    // The work limit ran out before the window was proven covered.
    return (instances: emitter.results, covered: false);
  }

  /// Without COUNT, the periods before the requested window cannot affect it,
  /// so expansion may start just before the window instead of at DTSTART.
  int _firstPeriodNear(_IcalTime start, DateTime? rangeStart) {
    if (count != null || rangeStart == null) return 0;
    final days = rangeStart.difference(start.toLocal()).inDays;
    final maxDaysPerUnit = switch (frequency) {
      'DAILY' => 1,
      'WEEKLY' => 7,
      'MONTHLY' => 31,
      _ => 366,
    };
    return max(0, days ~/ (maxDaysPerUnit * interval) - 1);
  }

  /// BYSETPOS=-1 is "the last of the period's candidates", e.g. the last
  /// weekday of a month.
  List<DateTime> _applySetPositions(List<DateTime> candidates) {
    if (bySetPos.isEmpty || candidates.isEmpty) return candidates;
    final sorted = candidates.toList()..sort();
    final picked = <DateTime>{};
    for (final position in bySetPos) {
      final index = position > 0 ? position - 1 : sorted.length + position;
      if (index >= 0 && index < sorted.length) picked.add(sorted[index]);
    }
    return picked.toList()..sort();
  }

  DateTime _at(DateTime wall, int year, int month, int day) =>
      DateTime.utc(year, month, day, wall.hour, wall.minute, wall.second);

  List<DateTime> _candidatesForPeriod(DateTime wall, int offset) {
    switch (frequency) {
      case 'DAILY':
        final day = _at(wall, wall.year, wall.month, wall.day + offset);
        return _matchesFilters(day) ? [day] : const [];
      case 'WEEKLY':
        // Weeks begin on WKST (Monday by default); with INTERVAL > 1 this
        // decides which weeks are skipped.
        final daysIntoWeek = (wall.weekday - weekStart + 7) % 7;
        final periodStart = DateTime.utc(
          wall.year,
          wall.month,
          wall.day - daysIntoWeek + offset * 7,
        );
        final weekdays = byDay.isEmpty
            ? {wall.weekday}
            : byDay.map((d) => d.weekday).toSet();
        return [
              for (final weekday in weekdays)
                _at(
                  wall,
                  periodStart.year,
                  periodStart.month,
                  periodStart.day + (weekday - weekStart + 7) % 7,
                ),
            ]
            .where((day) => byMonth.isEmpty || byMonth.contains(day.month))
            .toList()
          ..sort();
      case 'MONTHLY':
        final month = DateTime.utc(wall.year, wall.month + offset);
        if (byMonth.isNotEmpty && !byMonth.contains(month.month)) {
          return const [];
        }
        return _daysInMonth(wall, month.year, month.month);
      case 'YEARLY':
        final year = wall.year + offset;
        // Day filters without BYMONTH apply to every month of the year.
        final months = byMonth.isNotEmpty
            ? (byMonth.toList()..sort())
            : byDay.isNotEmpty || byMonthDay.isNotEmpty
            ? [for (var month = 1; month <= 12; month++) month]
            : [wall.month];
        return [for (final month in months) ..._daysInMonth(wall, year, month)];
    }
    return const [];
  }

  bool _matchesFilters(DateTime day) {
    if (byMonth.isNotEmpty && !byMonth.contains(day.month)) return false;
    if (byMonthDay.isNotEmpty) {
      final lastDay = DateTime.utc(day.year, day.month + 1, 0).day;
      final matches = byMonthDay.any(
        (d) => d > 0 ? d == day.day : lastDay + d + 1 == day.day,
      );
      if (!matches) return false;
    }
    if (byDay.isNotEmpty && !byDay.any((d) => d.weekday == day.weekday)) {
      return false;
    }
    return true;
  }

  List<DateTime> _daysInMonth(DateTime wall, int year, int month) {
    final lastDay = DateTime.utc(year, month + 1, 0).day;
    final byMonthDays = byMonthDay.isEmpty
        ? null
        : {
            for (final d in byMonthDay)
              if ((d > 0 ? d : lastDay + d + 1) case final day
                  when day >= 1 && day <= lastDay)
                day,
          };
    final byWeekdays = byDay.isEmpty ? null : _byDayIn(year, month, lastDay);
    final Set<int> days;
    if (byMonthDays != null && byWeekdays != null) {
      // Both filters apply; ordinals keep their meaning (1MO is the first).
      days = byMonthDays.intersection(byWeekdays);
    } else {
      days = byMonthDays ?? byWeekdays ?? {if (wall.day <= lastDay) wall.day};
    }
    return [
      for (final day in days.toList()..sort()) _at(wall, year, month, day),
    ];
  }

  Set<int> _byDayIn(int year, int month, int lastDay) {
    final days = <int>{};
    for (final rule in byDay) {
      final matching = [
        for (var day = 1; day <= lastDay; day++)
          if (DateTime.utc(year, month, day).weekday == rule.weekday) day,
      ];
      final ordinal = rule.ordinal;
      if (ordinal == null) {
        days.addAll(matching);
      } else {
        final index = ordinal > 0 ? ordinal - 1 : matching.length + ordinal;
        if (index >= 0 && index < matching.length) days.add(matching[index]);
      }
    }
    return days;
  }
}

/// Applies COUNT, UNTIL and the requested window while a rule is expanded.
class _Emitter {
  final _RecurrenceRule rule;
  final DateTime? rangeStart;
  final int rangeEndMillis;
  final int? untilMillis;
  final DateTime? untilDate;
  final List<_IcalTime> results = [];
  int produced = 0;

  /// The occurrence limit stopped expansion before the series or the window
  /// ended, so later occurrences in the window are unknown.
  bool capped = false;

  _Emitter(this.rule, _IcalTime start, this.rangeStart, DateTime rangeEnd)
    : rangeEndMillis = rangeEnd.millisecondsSinceEpoch,
      // A DATE UNTIL is a calendar date, compared with each occurrence's date.
      untilDate = rule.until?.isDate == true ? rule.until!.wallDate : null,
      untilMillis = rule.until?.isDate == true
          ? null
          : rule.until?.toLocal().millisecondsSinceEpoch;

  /// Returns false once the series ends or enough occurrences were produced.
  bool emit(_IcalTime instance) {
    final millis = instance.instantMillis;
    if (untilDate != null && instance.wallDate.isAfter(untilDate!)) {
      return false;
    }
    if (untilMillis != null && millis > untilMillis!) return false;
    if (millis > rangeEndMillis) return false;
    if (rule.count != null && produced >= rule.count!) return false;
    produced++;
    final start = rangeStart;
    if (start == null || millis >= start.millisecondsSinceEpoch) {
      results.add(instance);
    }
    if (results.length >= IcalParser._maxOccurrencesPerEvent) {
      capped = true;
      return false;
    }
    return true;
  }
}
