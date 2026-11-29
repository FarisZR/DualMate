import 'dart:io';

import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/service/ical/ical_schedule_source.dart';
import 'package:flutter_test/flutter_test.dart';

Future<IcalScheduleSource> _serve(int status, String body) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    request.response.statusCode = status;
    request.response.write(body);
    await request.response.close();
  });
  return IcalScheduleSource()
    ..setIcalUrl('http://127.0.0.1:${server.port}/calendar.ics');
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
    });
  }
}
