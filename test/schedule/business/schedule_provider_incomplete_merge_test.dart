import 'dart:io';

import 'package:dualmate/common/logging/crash_reporting.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_information.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/model/timetable_configuration.dart';
import 'package:flutter_test/flutter_test.dart';

import '../schedule_test_data.dart';

void main() {
  for (final (description, validExtra, hasExtraCache, extraUnavailable) in [
    ('an invalid additional link keeps cached classes', false, true, false),
    ('a partial additional feed keeps cached classes', true, true, false),
    (
      'a partial additional feed shows its classes when uncached',
      true,
      false,
      false,
    ),
    (
      'an unavailable additional feed keeps cached classes without reporting a parser error',
      true,
      true,
      true,
    ),
  ]) {
    test(description, () async {
      final reported = <Object>[];
      final originalReporter = reportExceptionImpl;
      reportExceptionImpl = (error, _) async => reported.add(error);
      addTearDown(() => reportExceptionImpl = originalReporter);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        final main = request.uri.path == '/main';
        if (!main && extraUnavailable) {
          request.response.statusCode = HttpStatus.serviceUnavailable;
          await request.response.close();
          return;
        }
        final title = main ? 'Main fresh' : 'Extra partial';
        final hour = main ? '09' : '11';
        final endHour = main ? '10' : '12';
        request.response.write('''
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:class
DTSTART:20261207T${hour}0000
DTEND:20261207T${endHour}0000
SUMMARY:$title
${main ? '' : 'RRULE:FREQ=HOURLY\n'}END:VEVENT
END:VCALENDAR
''');
        await request.response.close();
      });
      final origin = 'http://127.0.0.1:${server.port}';
      final stack = await ScheduleTestStack.open(
        null,
        configurations: [
          _timetable('main', '$origin/main'),
          _timetable('extra', validExtra ? '$origin/extra' : 'invalid-link'),
        ],
      );
      final start = DateTime(2026, 12, 7);
      final end = DateTime(2026, 12, 14);
      final previousQuery = DateTime(2026, 12, 1);
      await insertScheduleRows(stack.access, [
        _entry('main', 'Main stale', 8),
        if (hasExtraCache) _entry('extra', 'Extra cached', 11),
      ], coverage: ScheduleQueryInformation(start, end, previousQuery));

      final result = await stack.provider.getUpdatedSchedule(
        start,
        end,
        CancellationToken(),
      );

      expect(result.isComplete, isFalse);
      expect(result.failedSourceIdentities, {'extra'});
      expect(reported, hasLength(validExtra && !extraUnavailable ? 1 : 0));
      expect(result.schedule.entries.map((e) => e.title), [
        'Main fresh',
        hasExtraCache ? 'Extra cached' : 'Extra partial',
      ]);
      final cached = await stack.provider.getUnfilteredCachedSchedule(
        start,
        end,
      );
      expect(cached.entries.map((e) => e.title), [
        'Main stale',
        if (hasExtraCache) 'Extra cached',
      ]);
      expect(
        await stack.provider.getLastQueryTimeForWindow(start, end),
        previousQuery,
      );
    });
  }
}

TimetableConfiguration _timetable(String id, String url) =>
    TimetableConfiguration(
      id: id,
      label: id,
      type: ScheduleSourceType.Ical,
      value: url,
      includeAll: true,
    );

ScheduleEntry _entry(String source, String title, int hour) => ScheduleEntry(
  start: DateTime(2026, 12, 7, hour),
  end: DateTime(2026, 12, 7, hour + 1),
  title: title,
  details: '',
  professor: '',
  room: '',
  type: ScheduleEntryType.Class,
  sourceIdentity: source,
);
