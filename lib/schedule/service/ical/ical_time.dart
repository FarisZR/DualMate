part of 'ical_parser.dart';

final _durationPattern = RegExp(
  r'^([+-])?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$',
);

_IcalDuration? _parseDuration(String value) {
  final normalized = value.trim().toUpperCase();
  final match = _durationPattern.firstMatch(normalized);
  if (match == null) return null;
  final parts = [
    for (var group = 2; group <= 6; group++)
      int.tryParse(match.group(group) ?? '0'),
  ];
  if (parts.any((part) => part == null)) return null;
  final [weeks, days, hours, minutes, seconds] = parts.cast<int>();
  if (weeks > 0 && (days > 0 || normalized.contains('T'))) return null;
  // Bound arithmetic to the span representable by iCalendar's four-digit years.
  const maxDays = 366 * 10000;
  if (weeks > maxDays ~/ 7 ||
      days > maxDays ||
      hours > maxDays * Duration.hoursPerDay ||
      minutes > maxDays * Duration.minutesPerDay ||
      seconds > maxDays * Duration.secondsPerDay) {
    return null;
  }
  final calendarDays = weeks * 7 + days;
  final time = Duration(hours: hours, minutes: minutes, seconds: seconds);
  if (calendarDays + time.inDays > maxDays) return null;
  final sign = match.group(1) == '-' ? -1 : 1;
  return _IcalDuration(days: sign * calendarDays, time: time * sign);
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

Map<String, _FeedZone> _readFeedZones(_IcalComponent calendar) => {
  for (final component in calendar.components('VTIMEZONE'))
    if (component.property('TZID')?.value.trim() case final id?)
      id: _FeedZone.from(component),
};

/// A feed-defined zone: an IANA location it names (`X-LIC-LOCATION`), or a
/// fixed offset when the zone has no daylight saving rules.
class _FeedZone {
  final String? location;
  final Duration? fixedOffset;

  const _FeedZone({this.location, this.fixedOffset});

  static _FeedZone from(_IcalComponent component) {
    final fixedOffset = _fixedOffsetOf(component);
    return _FeedZone(
      fixedOffset: fixedOffset,
      location: component.property('X-LIC-LOCATION')?.value.trim(),
    );
  }

  static Duration? _fixedOffsetOf(_IcalComponent component) {
    if (component.components('DAYLIGHT').isNotEmpty) return null;
    final offsets = {
      for (final standard in component.components('STANDARD')) ...[
        _parseOffset(standard.property('TZOFFSETFROM')?.value.trim()),
        _parseOffset(standard.property('TZOFFSETTO')?.value.trim()),
      ],
    };
    return offsets.length == 1 ? offsets.single : null;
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

  final bool hasUnresolvedZone;

  _IcalTime(
    this.wall, {
    required this.isDate,
    required this.zone,
    this.location,
    this.fixedOffset,
    this.hasUnresolvedZone = false,
  });

  int get year => wall.year;
  int get month => wall.month;
  int get day => wall.day;

  late final wallDate = DateTime.utc(wall.year, wall.month, wall.day);

  _IcalTime withWall(DateTime nextWall) => _IcalTime(
    nextWall,
    isDate: isDate,
    zone: zone,
    location: location,
    fixedOffset: fixedOffset,
    hasUnresolvedZone: hasUnresolvedZone,
  );

  static final RegExp _pattern = RegExp(
    r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(Z)?)?$',
  );

  static _IcalTime? parse(
    String value,
    Map<String, String> params, {
    Map<String, _FeedZone> zones = const {},
  }) {
    final match = _pattern.firstMatch(value.trim().toUpperCase());
    if (match == null) return null;
    final isDate = match.group(4) == null;
    final wall = _parseWallTime(match);
    if (wall == null) return null;
    final type = params['VALUE']?.toUpperCase();
    if (type != null && type != (isDate ? 'DATE' : 'DATE-TIME')) return null;
    final tzid = params['TZID'];
    final isUtc = match.group(7) != null;
    if (tzid != null && (isDate || isUtc || tzid.isEmpty)) return null;
    if (isDate) {
      return _IcalTime(wall, isDate: true, zone: _ZoneKind.floating);
    }
    if (isUtc) {
      return _IcalTime(wall, isDate: false, zone: _ZoneKind.utc);
    }
    return _zoned(wall, tzid, zones);
  }

  static DateTime? _parseWallTime(RegExpMatch match) {
    int part(int group) => int.parse(match.group(group) ?? '0');
    final year = part(1);
    final month = part(2);
    final day = part(3);
    final hour = part(4);
    final minute = part(5);
    // Dart has no leap seconds. RFC 5545 permits reading 60 as 59.
    final second = part(6) == 60 ? 59 : part(6);
    final wall = DateTime.utc(year, month, day, hour, minute, second);
    if (wall.year != year ||
        wall.month != month ||
        wall.day != day ||
        wall.hour != hour ||
        wall.minute != minute ||
        wall.second != second) {
      return null;
    }
    return wall;
  }

  static _IcalTime _zoned(
    DateTime wall,
    String? tzid,
    Map<String, _FeedZone> zones,
  ) {
    if (tzid == null) {
      return _IcalTime(wall, isDate: false, zone: _ZoneKind.floating);
    }
    final feedZone = zones[tzid];
    if (feedZone?.fixedOffset case final offset?) {
      return _IcalTime(
        wall,
        isDate: false,
        zone: _ZoneKind.fixed,
        fixedOffset: offset,
      );
    }
    final feedLocation = _resolveLocation(feedZone?.location);
    final location = feedLocation ?? _resolveLocation(tzid);
    if (location != null) {
      return _IcalTime(
        wall,
        isDate: false,
        zone: _ZoneKind.named,
        location: location,
        hasUnresolvedZone: feedZone != null && feedLocation == null,
      );
    }
    return _IcalTime(
      wall,
      isDate: false,
      zone: _ZoneKind.floating,
      hasUnresolvedZone: true,
    );
  }

  static tz.Location? _resolveLocation(String? tzid) {
    if (tzid == null || tzid.isEmpty) return null;
    // Each parser isolate owns its own time zone database.
    if (!tz.timeZoneDatabase.isInitialized) tz_data.initializeTimeZones();
    final name = tzid.startsWith('/') ? tzid.substring(1) : tzid;
    return tz.timeZoneDatabase.locations[_windowsZoneNames[name] ?? name];
  }

  /// Zone names Outlook and Exchange use for German-speaking campuses.
  static const Map<String, String> _windowsZoneNames = {
    'W. Europe Standard Time': 'Europe/Berlin',
    'Central Europe Standard Time': 'Europe/Budapest',
    'Romance Standard Time': 'Europe/Paris',
    'GMT Standard Time': 'Europe/London',
    'UTC': 'UTC',
  };

  late final _local = _resolveLocalTime();

  DateTime toLocal() => _local;

  DateTime _resolveLocalTime() {
    switch (zone) {
      case _ZoneKind.utc:
        return wall.toLocal();
      case _ZoneKind.named:
        return DateTime.fromMillisecondsSinceEpoch(_namedInstant(location!));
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

  int _namedInstant(tz.Location location) {
    final zoned = tz.TZDateTime(
      location,
      year,
      month,
      day,
      wall.hour,
      wall.minute,
      wall.second,
    );
    final instant = zoned.millisecondsSinceEpoch;
    final zone = location.lookupTimeZone(instant);
    final previous = location.lookupTimeZone(zone.start - 1);
    final earlier =
        wall.millisecondsSinceEpoch - previous.timeZone.offset.inMilliseconds;
    // RFC 5545 selects the first occurrence of a repeated local time.
    return earlier >= previous.start && earlier < zone.start
        ? earlier
        : instant;
  }

  (bool, int) get recurrenceKey => (isDate, instantMillis);

  late final instantMillis = isDate
      ? DateTime(year, month, day).millisecondsSinceEpoch
      : _local.millisecondsSinceEpoch;
}
