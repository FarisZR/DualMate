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
  for (final (mainHadClass, refreshOverlap) in [
    (true, false),
    (false, false),
    (true, true),
  ]) {
    test(
      'a rotating outage retains the last complete main result '
      '(has class: $mainHadClass, overlapping refresh: $refreshOverlap)',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        String? failedPath = '/extra';
        server.listen((request) async {
          final main = request.uri.path == '/main';
          if (request.uri.path == failedPath) {
            request.response.statusCode = HttpStatus.serviceUnavailable;
          } else {
            request.response.writeln('BEGIN:VCALENDAR');
            if (!main || mainHadClass) {
              final title = main ? 'Main fresh' : 'Extra fresh';
              request.response.write('''
BEGIN:VEVENT
UID:class
DTSTART:20261211T090000
DTEND:20261211T100000
SUMMARY:$title
END:VEVENT
''');
            }
            request.response.writeln('END:VCALENDAR');
          }
          await request.response.close();
        });
        final url = 'http://127.0.0.1:${server.port}';
        final stack = await ScheduleTestStack.open(
          null,
          configurations: [
            _timetable('main', '$url/main'),
            _timetable('extra', '$url/extra'),
          ],
        );
        final start = DateTime(2026, 12, 7);
        final end = DateTime(2026, 12, 14);
        final oldQuery = DateTime(2026, 12, 1);
        await insertScheduleRows(stack.access, [
          _entry('main', 'Main stale', 8),
        ], coverage: ScheduleQueryInformation(start, end, oldQuery));
        final first = await stack.provider.getUpdatedSchedule(
          start,
          end,
          CancellationToken(),
        );
        expect(first.schedule.entries.map((entry) => entry.title), [
          if (mainHadClass) 'Main fresh',
        ]);

        if (refreshOverlap) {
          failedPath = null;
          final shortResult = await stack.provider.getUpdatedSchedule(
            start,
            DateTime(2026, 12, 9),
            CancellationToken(),
          );
          expect(shortResult.isComplete, isTrue);
          expect(shortResult.schedule.entries, isEmpty);
        }
        final lastFullQuery = await stack.provider.getLastQueryTimeForWindow(
          start,
          end,
        );
        failedPath = '/main';
        final second = await stack.provider.getUpdatedSchedule(
          start,
          end,
          CancellationToken(),
        );
        expect(
          second.schedule.entries.map((entry) => entry.title),
          unorderedEquals([if (mainHadClass) 'Main fresh', 'Extra fresh']),
        );
        expect(
          await stack.provider.getLastQueryTimeForWindow(start, end),
          lastFullQuery,
        );
      },
    );
  }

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
