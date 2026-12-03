import 'dart:io';

import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/service/rapla/rapla_schedule_source.dart';
import 'package:flutter_test/flutter_test.dart';

/// Serves a valid week page except for the dates in [failingDays].
Future<RaplaScheduleSource> _serveRapla(Set<String> failingDays) async {
  final week = await File(
    '${Directory.current.path}/test/schedule/service/rapla/html_resources/rapla_week_response.html',
  ).readAsString();
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    final query = request.uri.queryParameters;
    if (failingDays.contains('${query['month']}-${query['day']}')) {
      request.response.statusCode = HttpStatus.serviceUnavailable;
      request.response.write('<html>Temporarily unavailable</html>');
    } else {
      request.response.write(week);
    }
    await request.response.close();
  });
  return RaplaScheduleSource(
    raplaUrl: 'http://127.0.0.1:${server.port}/rapla?key=test',
  );
}

/// Some Rapla instances answer with the whole month of the requested day.
Future<RaplaScheduleSource> _serveMonths({required bool failDecember}) async {
  String month(String name, int day, String title) =>
      '<div><div class="title">$name 2026</div>'
      '<table class="month_table"><tr><td class="month_cell"><div>$day</div>'
      '<div class="month_block"><a href="#">08:00 -09:00<br>$title</a></div>'
      '</td></tr></table></div>';
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    if (request.uri.queryParameters['month'] == '11') {
      request.response.write(month('November', 30, 'November class'));
    } else if (failDecember) {
      request.response.statusCode = HttpStatus.serviceUnavailable;
    } else {
      request.response.write(month('Dezember', 1, 'December class'));
    }
    await request.response.close();
  });
  return RaplaScheduleSource(
    raplaUrl: 'http://127.0.0.1:${server.port}/rapla?key=test',
  );
}

Future<RaplaScheduleSource> _serveWeekWithoutYear() async {
  final week = await File(
    'test/schedule/service/rapla/html_resources/rapla_week_response.html',
  ).readAsString();
  final withoutYear = week.replaceFirst(
    RegExp(r'<select name="year">[\s\S]*?</select>'),
    '',
  );
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    request.response.write(withoutYear);
    await request.response.close();
  });
  return RaplaScheduleSource(
    raplaUrl: 'http://127.0.0.1:${server.port}/rapla?key=test',
  );
}

void main() {
  // The week of November 30, 2026 crosses into December, so the source also
  // requests the following week.
  final start = DateTime(2026, 11, 30);
  final end = DateTime(2026, 12, 7);

  test(
    'a yearless weekly response can be dated from the requested week',
    () async {
      final monday = DateTime(2022, 2, 21);
      final source = await _serveWeekWithoutYear();
      final result = await source.querySchedule(monday, DateTime(2022, 2, 28));

      expect(result.isComplete, isTrue);
      expect(result.schedule.entries, isNotEmpty);
      expect(result.schedule.entries.first.start.year, 2022);
    },
  );

  test('a yearless response for a different week stays incomplete', () async {
    final monday = DateTime(2022, 2, 14);
    final source = await _serveWeekWithoutYear();
    final result = await source.querySchedule(monday, DateTime(2022, 2, 21));

    expect(result.isComplete, isFalse);
    expect(result.schedule.entries, isEmpty);
    expect(
      result.browserFallbackUrl,
      source.buildRequestUri(monday).toString(),
    );
  });

  test(
    'a failed page after the requested week keeps the result complete',
    () async {
      final source = await _serveRapla({'12-7'});

      final result = await source.querySchedule(
        start,
        end,
        CancellationToken(),
      );

      expect(result.hasError, isTrue);
      expect(result.isComplete, isTrue);
      expect(result.errors.single.shouldReport, isFalse);
      expect(result.browserFallbackUrl, isNull);
    },
  );

  test('a failed requested week marks the result incomplete', () async {
    final source = await _serveRapla({'11-30'});

    final result = await source.querySchedule(start, end, CancellationToken());

    expect(result.isComplete, isFalse);
    expect(result.errors.single.shouldReport, isFalse);
  });

  test('a month page reads the requested days of the next month', () async {
    final source = await _serveMonths(failDecember: false);

    final result = await source.querySchedule(start, end, CancellationToken());

    expect(result.isComplete, isTrue);
    expect(result.schedule.entries.map((entry) => entry.title), [
      'November class',
      'December class',
    ]);
  });

  test('a failed next month page leaves requested days missing', () async {
    final source = await _serveMonths(failDecember: true);

    final result = await source.querySchedule(start, end, CancellationToken());

    expect(result.isComplete, isFalse);
  });
}
