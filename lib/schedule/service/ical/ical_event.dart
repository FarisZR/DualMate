part of 'ical_parser.dart';

class _IcalEvent {
  final String? uid;
  final String summary;
  final String location;
  final String description;
  final _IcalTime start;
  final _IcalTime? end;
  final _IcalDuration? duration;
  final String? rrule;
  final List<_IcalTime> rdates;
  final List<_IcalTime> exdates;
  final _IcalTime? recurrenceId;
  final bool isCancelled;

  bool get hasRecurrenceSet =>
      rrule != null || rdates.isNotEmpty || exdates.isNotEmpty;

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

  static _IcalEvent? read(
    _IcalComponent component,
    Map<String, String> zones,
    List<ParseError> errors,
  ) {
    final props = _EventProperties(component, zones, errors);
    final isCancelled = props.value('STATUS')?.toUpperCase() == 'CANCELLED';
    final recurrenceId = props.time('RECURRENCE-ID');
    if (recurrenceId == null && component.property('RECURRENCE-ID') != null) {
      return null;
    }
    final start = props.time('DTSTART') ?? (isCancelled ? recurrenceId : null);
    if (start == null) {
      if (component.property('DTSTART') == null) {
        props.report('Missing DTSTART');
      }
      return null;
    }
    if (component.property('RECURRENCE-ID')?.params['RANGE']?.toUpperCase() ==
        'THISANDFUTURE') {
      props.report('Unsupported RANGE=THISANDFUTURE');
    }
    final span = props.spanFrom(start);
    if (span == null) return null;
    return _IcalEvent(
      uid: props.value('UID'),
      summary: component.property('SUMMARY')?.text ?? '',
      location: component.property('LOCATION')?.text ?? '',
      description: component.property('DESCRIPTION')?.text ?? '',
      start: start,
      end: span.end,
      duration: span.duration,
      rrule: props.value('RRULE'),
      rdates: props.times('RDATE'),
      exdates: props.times('EXDATE'),
      recurrenceId: recurrenceId,
      isCancelled: isCancelled,
    );
  }

  /// Approximate length of the original event, used to widen the expansion
  /// window and for all-day spans.
  late final originalDuration = _readOriginalDuration();

  Duration _readOriginalDuration() {
    final explicit = duration;
    if (explicit != null) return explicit.approximate;
    final originalStart = start;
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

  Duration get recurrenceLookback {
    // Calendar-day durations can be longer than elapsed days across a change
    // of UTC offset. The exact occurrence span is used when trimming.
    final offsetAllowance = start.isDate || (duration?.days ?? 0) > 0
        ? const Duration(days: 1)
        : Duration.zero;
    return originalDuration + offsetAllowance;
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
      endInstant = startInstant.add(originalDuration);
    }
    return endInstant.isAfter(startInstant) ? endInstant : null;
  }

  // Date-only events display across the same teaching hours as Rapla holidays.
  static const _allDayStartHour = 8;
  static const _allDayEndHour = 18;

  Iterable<({DateTime start, DateTime end})> spansAt(
    _IcalTime occurrence, {
    required DateTime from,
    required DateTime to,
  }) sync* {
    if (!occurrence.isDate) {
      final start = occurrence.toLocal();
      final end = endFor(occurrence);
      if (end != null && end.isAfter(from) && start.isBefore(to)) {
        yield (start: start, end: end);
      }
      return;
    }
    final first = from.toLocal();
    final offset = max(
      0,
      DateTime.utc(
        first.year,
        first.month,
        first.day,
      ).difference(occurrence.wallDate).inDays,
    );
    final days = originalDuration.inDays;
    for (var day = offset; day < days; day++) {
      final start = _dayTime(occurrence, day, _allDayStartHour);
      if (!start.isBefore(to)) break;
      final end = _dayTime(occurrence, day, _allDayEndHour);
      if (end.isAfter(from)) yield (start: start, end: end);
    }
  }

  DateTime _dayTime(_IcalTime occurrence, int offset, int hour) => DateTime(
    occurrence.year,
    occurrence.month,
    occurrence.day + offset,
    hour,
  );

  ScheduleEntry toEntry(DateTime start, DateTime end) => ScheduleEntry(
    start: start,
    end: end,
    room: location,
    title: summary,
    type: ScheduleEntryType.Class,
    details: description,
    professor: '',
    externalId: (uid?.isNotEmpty ?? false) ? uid : null,
  );
}

class _EventProperties {
  final _IcalComponent component;
  final Map<String, String> zones;
  final List<ParseError> errors;
  final _reportedProblems = <String>{};

  _EventProperties(this.component, this.zones, this.errors);

  String? value(String name) => component.property(name)?.value.trim();

  _IcalTime? time(String name) {
    final property = component.property(name);
    return property == null ? null : _readTime(property, property.value);
  }

  List<_IcalTime> times(String name) => [
    for (final property in component.properties)
      if (property.name == name)
        for (final value in property.value.split(','))
          if (_readTime(property, value) case final time?) time,
  ];

  ({_IcalTime? end, _IcalDuration? duration})? spanFrom(_IcalTime start) {
    final end = time('DTEND');
    if (end == null && value('DTEND') != null) return null;

    final rawDuration = value('DURATION');
    final duration = rawDuration == null ? null : _parseDuration(rawDuration);
    if (rawDuration != null && duration == null) {
      report('Unreadable DURATION');
      return null;
    }

    final valid = end != null
        ? duration == null &&
              end.isDate == start.isDate &&
              end.instantMillis > start.instantMillis
        : duration == null ||
              (duration.approximate > Duration.zero &&
                  (!start.isDate || duration.time == Duration.zero));
    if (!valid) {
      report('Invalid event span');
      return null;
    }
    return (end: end, duration: duration);
  }

  _IcalTime? _readTime(_IcalProperty property, String value) {
    final time = _IcalTime.parse(value, property.params, zones: zones);
    if (time == null) {
      report('Unreadable ${property.name}');
    } else if (time.hasUnresolvedZone) {
      report('Unknown time zone');
    }
    return time;
  }

  void report(String problem) {
    if (_reportedProblems.add(problem)) {
      errors.add(ParseError.missingRange(problem, StackTrace.current));
    }
  }
}
