part of 'ical_parser.dart';

const _defaultExpansionHorizon = Duration(days: 2 * 366);

List<_IcalTime> _ruleStarts(
  _IcalEvent event,
  DateTime? from,
  DateTime? to,
  List<ParseError> errors,
) {
  final start = event.start;
  final rule = event.rrule;
  if (rule == null) return [start];
  final parsed = _RecurrenceRule.parse(rule);
  if (parsed == null) {
    errors.add(
      ParseError.missingRange(
        'Unsupported recurrence rule for ${event.summary}: $rule',
        StackTrace.current,
      ),
    );
    return [start];
  }
  final expansion = parsed.expand(
    start,
    rangeStart: from?.subtract(event.recurrenceLookback),
    rangeEnd: to ?? start.toLocal().add(_defaultExpansionHorizon),
    overlapsWindow: (instance) =>
        event.spansAt(instance, from: from, to: to).isNotEmpty,
  );
  if (!expansion.covered) {
    errors.add(
      ParseError.missingRange(
        'Recurrence of ${event.summary} exceeds the expansion limit',
        StackTrace.current,
      ),
    );
  }
  return expansion.instances;
}

enum _Frequency {
  daily(1),
  weekly(7),
  monthly(31),
  yearly(366);

  final int maxDaysPerPeriod;
  const _Frequency(this.maxDaysPerPeriod);

  static _Frequency parse(String? name) {
    for (final frequency in values) {
      if (frequency.name.toUpperCase() == name) return frequency;
    }
    throw FormatException('Unsupported FREQ $name');
  }
}

class _RecurrenceRule {
  static const _maxPeriods = 5000;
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

  final _Frequency frequency;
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
    final frequency = _Frequency.parse(parts['FREQ']);
    final bySetPos = _numbers(parts['BYSETPOS']);
    // BYSETPOS picks from the set of a period; DAILY periods have one day.
    if (bySetPos.isNotEmpty && frequency == _Frequency.daily) {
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
    _Frequency frequency,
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
      if (ordinal != null && frequency != _Frequency.monthly) {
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
    required bool Function(_IcalTime) overlapsWindow,
  }) {
    final emitter = _Emitter(this, rangeStart, rangeEnd, overlapsWindow);
    // DTSTART is always the first instance.
    if (!emitter.emit(start)) {
      return (instances: emitter.results, covered: !emitter.capped);
    }

    final wall = start.wall;
    final startMillis = start.instantMillis;
    final firstPeriod = _firstPeriodNear(start, rangeStart);
    for (
      var period = firstPeriod;
      period < firstPeriod + _maxPeriods;
      period++
    ) {
      final anchor = _periodStart(wall, period * interval);
      if (emitter.hasEndedBefore(start.withWall(anchor))) {
        return (instances: emitter.results, covered: true);
      }
      final candidates = _applySetPositions(_candidatesForPeriod(wall, anchor));
      for (final candidate in candidates) {
        final instance = start.withWall(candidate);
        if (instance.instantMillis <= startMillis) continue;
        if (!emitter.emit(instance)) {
          return (instances: emitter.results, covered: !emitter.capped);
        }
      }
    }
    final nextAnchor = _periodStart(
      wall,
      (firstPeriod + _maxPeriods) * interval,
    );
    return (
      instances: emitter.results,
      covered: emitter.hasEndedBefore(start.withWall(nextAnchor)),
    );
  }

  /// Without COUNT, the periods before the requested window cannot affect it,
  /// so expansion may start just before the window instead of at DTSTART.
  int _firstPeriodNear(_IcalTime start, DateTime? rangeStart) {
    if (count != null || rangeStart == null) return 0;
    final days = rangeStart.difference(start.toLocal()).inDays;
    return max(0, days ~/ (frequency.maxDaysPerPeriod * interval) - 1);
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

  DateTime _periodStart(DateTime wall, int offset) => switch (frequency) {
    _Frequency.daily => _at(wall, wall.year, wall.month, wall.day + offset),
    _Frequency.weekly => _at(
      wall,
      wall.year,
      wall.month,
      wall.day - (wall.weekday - weekStart + 7) % 7 + offset * 7,
    ),
    _Frequency.monthly => _at(wall, wall.year, wall.month + offset, 1),
    _Frequency.yearly => _at(wall, wall.year + offset, 1, 1),
  };

  List<DateTime> _candidatesForPeriod(DateTime wall, DateTime anchor) {
    switch (frequency) {
      case _Frequency.daily:
        return _matchesFilters(anchor) ? [anchor] : const [];
      case _Frequency.weekly:
        final weekdays = byDay.isEmpty
            ? {wall.weekday}
            : byDay.map((d) => d.weekday).toSet();
        return [
              for (final weekday in weekdays)
                _at(
                  wall,
                  anchor.year,
                  anchor.month,
                  anchor.day + (weekday - weekStart + 7) % 7,
                ),
            ]
            .where((day) => byMonth.isEmpty || byMonth.contains(day.month))
            .toList()
          ..sort();
      case _Frequency.monthly:
        if (byMonth.isNotEmpty && !byMonth.contains(anchor.month))
          return const [];
        return _daysInMonth(wall, anchor.year, anchor.month);
      case _Frequency.yearly:
        // Day filters without BYMONTH apply across the year.
        final months = byMonth.isNotEmpty
            ? (byMonth.toList()..sort())
            : byDay.isNotEmpty || byMonthDay.isNotEmpty
            ? [for (var month = 1; month <= 12; month++) month]
            : [wall.month];
        return [
          for (final month in months) ..._daysInMonth(wall, anchor.year, month),
        ];
    }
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

class _Emitter {
  final _RecurrenceRule rule;
  static const _maxOccurrences = 2000;

  final int? rangeStartMillis;
  final int rangeEndMillis;
  final bool Function(_IcalTime) overlapsWindow;
  final int? untilMillis;
  final DateTime? untilDate;
  final List<_IcalTime> results = [];
  int produced = 0;

  /// The occurrence limit stopped expansion before the series or the window
  /// ended, so later occurrences in the window are unknown.
  bool capped = false;

  _Emitter(
    this.rule,
    DateTime? rangeStart,
    DateTime rangeEnd,
    this.overlapsWindow,
  ) : rangeStartMillis = rangeStart?.millisecondsSinceEpoch,
      rangeEndMillis = rangeEnd.millisecondsSinceEpoch,
      untilDate = rule.until?.isDate == true ? rule.until!.wallDate : null,
      untilMillis = rule.until?.isDate == true
          ? null
          : rule.until?.toLocal().millisecondsSinceEpoch;

  bool hasEndedBefore(_IcalTime instance) =>
      _hasEndedBefore(instance, instance.instantMillis);

  bool _hasEndedBefore(_IcalTime instance, int millis) =>
      (untilDate?.isBefore(instance.wallDate) ?? false) ||
      (untilMillis != null && millis > untilMillis!) ||
      millis >= rangeEndMillis ||
      (rule.count != null && produced >= rule.count!);

  bool emit(_IcalTime instance) {
    final millis = instance.instantMillis;
    if (_hasEndedBefore(instance, millis)) return false;
    produced++;
    if (rangeStartMillis != null && millis < rangeStartMillis!) return true;
    if (!overlapsWindow(instance)) return true;
    if (results.length == _maxOccurrences) {
      capped = true;
      return false;
    }
    results.add(instance);
    return true;
  }
}
