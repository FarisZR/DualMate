part of 'ical_parser.dart';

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

Map<String, _FeedZone> _readFeedZones(_IcalComponent calendar) => {
  for (final component in calendar.components('VTIMEZONE'))
    if (component.property('TZID')?.value.trim() case final id?)
      if (_FeedZone.from(component) case final zone?) id: zone,
};

/// A feed-defined zone: an IANA location it names (`X-LIC-LOCATION`), or a
/// fixed offset when the zone has no daylight saving rules.
class _FeedZone {
  final String? location;
  final Duration? fixedOffset;

  const _FeedZone({this.location, this.fixedOffset});

  static _FeedZone? from(_IcalComponent component) {
    final location = component.property('X-LIC-LOCATION')?.value.trim();
    if (location != null) return _FeedZone(location: location);
    if (component.components('DAYLIGHT').isNotEmpty) return null;
    final offsets = {
      for (final standard in component.components('STANDARD'))
        _parseOffset(standard.property('TZOFFSETTO')?.value.trim()),
    };
    if (offsets.length != 1 || offsets.single == null) return null;
    return _FeedZone(fixedOffset: offsets.single);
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

  static _IcalTime? parse(
    String value,
    Map<String, String> params, {
    Map<String, _FeedZone> zones = const {},
  }) {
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
    return _zoned(wall, params['TZID'], zones);
  }

  static _IcalTime _zoned(
    DateTime wall,
    String? tzid,
    Map<String, _FeedZone> zones,
  ) {
    if (tzid == null || tzid.isEmpty) {
      return _IcalTime(wall, isDate: false, zone: _ZoneKind.floating);
    }
    final feedZone = zones[tzid];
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

  (bool, int) get recurrenceKey => (isDate, instantMillis);

  int get instantMillis => isDate
      ? DateTime(year, month, day).millisecondsSinceEpoch
      : toLocal().millisecondsSinceEpoch;
}
