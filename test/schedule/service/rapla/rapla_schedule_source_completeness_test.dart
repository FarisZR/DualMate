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

void main() {
  // The week of November 30, 2026 crosses into December, so the source also
  // requests the following week.
  final start = DateTime(2026, 11, 30);
  final end = DateTime(2026, 12, 7);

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
    },
  );

  test('a failed requested week marks the result incomplete', () async {
    final source = await _serveRapla({'11-30'});

    final result = await source.querySchedule(start, end, CancellationToken());

    expect(result.isComplete, isFalse);
  });
}
