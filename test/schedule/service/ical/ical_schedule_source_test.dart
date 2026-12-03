import 'dart:io';
import 'dart:convert';

import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/service/ical/ical_schedule_source.dart';
import 'package:flutter_test/flutter_test.dart';

Future<IcalScheduleSource> _serve(
  int status,
  String body, {
  List<int>? bytes,
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    request.response.statusCode = status;
    request.response.add(bytes ?? utf8.encode(body));
    await request.response.close();
  });
  return IcalScheduleSource('http://127.0.0.1:${server.port}/calendar.ics');
}

void main() {
  final start = DateTime(2000);
  final end = DateTime(2100);

  test('a calendar response is complete', () async {
    final calendar = await File(
      '${Directory.current.path}/test/schedule/service/ical/file_resources/ical_test.ics',
    ).readAsString();
    final source = await _serve(HttpStatus.ok, calendar);

    final result = await source.querySchedule(start, end, CancellationToken());

    expect(result.isComplete, isTrue);
    expect(result.schedule.entries, isNotEmpty);
  });

  for (final (status, body) in [
    (HttpStatus.serviceUnavailable, '<html>Temporarily unavailable</html>'),
    (HttpStatus.ok, '<html>Sign in to this network</html>'),
    (
      HttpStatus.ok,
      'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\n'
          'SUMMARY:Morning class\r\nDTSTART:20261201T090000\r\n',
    ),
  ]) {
    test('a $status response without a calendar keeps the cache', () async {
      final source = await _serve(status, body);

      final result = await source.querySchedule(
        start,
        end,
        CancellationToken(),
      );

      expect(result.isComplete, isFalse);
      expect(result.schedule.entries, isEmpty);
      expect(result.errors.every((error) => error.shouldReport), status < 300);
    });
  }

  test('an empty calendar is complete', () async {
    final source = await _serve(
      HttpStatus.ok,
      'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nEND:VCALENDAR\r\n',
    );

    final result = await source.querySchedule(start, end, CancellationToken());

    expect(result.isComplete, isTrue);
    expect(result.schedule.entries, isEmpty);
  });

  test('component names are case insensitive throughout the feed', () async {
    final source = await _serve(
      HttpStatus.ok,
      'begin:vcalendar\r\nversion:2.0\r\nbegin:vevent\r\n'
      'dtstart:20261201T090000\r\ndtend:20261201T100000\r\n'
      'summary:Morning class\r\nend:vevent\r\nend:vcalendar\r\n',
    );
    final result = await source.querySchedule(start, end);
    expect(result.isComplete, isTrue);
    expect(result.schedule.entries.single.title, 'Morning class');
  });

  test('unfolds a line split inside a UTF-8 character', () async {
    final source = await _serve(
      HttpStatus.ok,
      '',
      bytes: [
        ...utf8.encode(
          'BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\n'
          'DTSTART:20261201T090000Z\r\nDURATION:PT1H\r\nSUMMARY:Caf',
        ),
        0xc3,
        0x0d,
        0x0a,
        0x20,
        0xa9,
        ...utf8.encode('  Lab\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n'),
      ],
    );
    final result = await source.querySchedule(start, end);
    expect(result.isComplete, isTrue);
    expect(result.schedule.entries.single.title, 'Café  Lab');
  });
}
