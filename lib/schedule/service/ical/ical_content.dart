part of 'ical_parser.dart';

final _fold = RegExp(r'\r?\n[ \t]');
final _lineBreak = RegExp(r'\r?\n');

class _IcalComponent {
  final String name;
  final properties = <_IcalProperty>[];
  final children = <_IcalComponent>[];

  _IcalComponent(this.name);

  _IcalProperty? property(String name) {
    for (final property in properties) {
      if (property.name == name) return property;
    }
    return null;
  }

  Iterable<_IcalComponent> components(String name) =>
      children.where((child) => child.name == name);
}

({List<_IcalComponent> calendars, bool complete}) _readCalendar(String data) {
  // RFC 5545 §3.1 unfolds a line break followed by one space or tab.
  final unfolded = data.replaceAll(_fold, '');
  final calendars = <_IcalComponent>[];
  final stack = <_IcalComponent>[];
  var complete = true;
  for (final line in unfolded.split(_lineBreak)) {
    if (line.trim().isEmpty) continue;
    final property = _IcalProperty.parse(line);
    if (property == null) {
      complete = false;
      continue;
    }
    switch (property.name) {
      case 'BEGIN':
        final name = property.value.trim().toUpperCase();
        if (!_canOpenComponent(name, stack.lastOrNull?.name)) {
          complete = false;
          continue;
        }
        final component = _IcalComponent(name);
        if (stack.isEmpty) calendars.add(component);
        stack.add(component);
      case 'END':
        if (stack.lastOrNull?.name != property.value.trim().toUpperCase()) {
          complete = false;
          continue;
        }
        final component = stack.removeLast();
        if (stack.isNotEmpty) stack.last.children.add(component);
      case _ when stack.isEmpty:
        complete = false;
      case _:
        stack.last.properties.add(property);
    }
  }
  return (
    calendars: calendars,
    complete: complete && stack.isEmpty && calendars.isNotEmpty,
  );
}

bool _canOpenComponent(String name, String? parent) => switch (name) {
  'VCALENDAR' => parent == null,
  'VEVENT' || 'VTIMEZONE' => parent == 'VCALENDAR',
  _ => name.isNotEmpty && parent != null,
};

class _IcalProperty {
  final String name;
  final Map<String, String> params;
  final String value;

  _IcalProperty(this.name, this.params, this.value);

  static _IcalProperty? parse(String line) {
    final parts = <String>[];
    var start = 0;
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final char = line.codeUnitAt(i);
      if (char == 0x22) inQuotes = !inQuotes;
      if (inQuotes) continue;
      if (char == 0x3a) {
        if (i == 0) return null;
        parts.add(line.substring(start, i));
        return _fromParts(parts, line.substring(i + 1));
      }
      if (char == 0x3b) {
        parts.add(line.substring(start, i));
        start = i + 1;
      }
    }
    return null;
  }

  static _IcalProperty? _fromParts(List<String> parts, String value) {
    final params = <String, String>{};
    for (final part in parts.skip(1)) {
      final eq = part.indexOf('=');
      if (eq <= 0) return null;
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

  static final _escape = RegExp(r'\\([nN,;\\])');

  String get text => value.replaceAllMapped(_escape, (match) {
    final escaped = match.group(1)!;
    return escaped == 'n' || escaped == 'N' ? '\n' : escaped;
  }).trim();
}
