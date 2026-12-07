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
  final sign = match.group(1) == '-' ? -1 : 1;
  return _IcalDuration(
    days: sign * (weeks * 7 + days),
    time: Duration(hours: hours, minutes: minutes, seconds: seconds) * sign,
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

enum _ZoneKind { floating, utc, named }

Map<String, String> _readFeedZones(_IcalComponent calendar) => {
  for (final component in calendar.components('VTIMEZONE'))
    if (component.property('TZID')?.value.trim() case final id?)
      if (component.property('X-LIC-LOCATION')?.value.trim()
          case final location? when location.isNotEmpty)
        id: location,
};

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
  final bool hasUnresolvedZone;

  _IcalTime(
    this.wall, {
    required this.isDate,
    required this.zone,
    this.location,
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
    hasUnresolvedZone: hasUnresolvedZone,
  );

  static final RegExp _pattern = RegExp(
    r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(Z)?)?$',
  );

  static _IcalTime? parse(
    String value,
    Map<String, String> params, {
    Map<String, String> zones = const {},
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
    Map<String, String> zones,
  ) {
    if (tzid == null) {
      return _IcalTime(wall, isDate: false, zone: _ZoneKind.floating);
    }
    final location = _resolveLocation(zones[tzid]) ?? _resolveLocation(tzid);
    if (location != null) {
      return _IcalTime(
        wall,
        isDate: false,
        zone: _ZoneKind.named,
        location: location,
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
        return DateTime.fromMillisecondsSinceEpoch(
          tz.TZDateTime(
            location!,
            year,
            month,
            day,
            wall.hour,
            wall.minute,
            wall.second,
          ).millisecondsSinceEpoch,
        );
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

  (bool, int) get recurrenceKey => (isDate, instantMillis);

  late final instantMillis = isDate
      ? DateTime(year, month, day).millisecondsSinceEpoch
      : _local.millisecondsSinceEpoch;
}
