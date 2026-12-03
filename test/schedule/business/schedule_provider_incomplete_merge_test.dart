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
      final stack = await _withFeeds(
        (id) => switch (id) {
          'main' => _event('Main fresh', '20261207', 9),
          _ when extraUnavailable => null,
          _ => _event('Extra partial', '20261207', 11, rule: 'FREQ=HOURLY'),
        },
        validExtra: validExtra,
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

Future<ScheduleTestStack> _withFeeds(
  String? Function(String id) eventFor, {
  bool validExtra = true,
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    final event = eventFor(request.uri.pathSegments.single);
    if (event == null) {
      request.response.statusCode = HttpStatus.serviceUnavailable;
    } else {
      request.response.write('BEGIN:VCALENDAR\n${event}END:VCALENDAR\n');
    }
    await request.response.close();
  });
  final origin = 'http://127.0.0.1:${server.port}';
  return ScheduleTestStack.open(
    null,
    configurations: [
      _timetable('main', '$origin/main'),
      _timetable('extra', validExtra ? '$origin/extra' : 'invalid-link'),
    ],
  );
}

String _event(String title, String day, int hour, {String? rule}) => [
  'BEGIN:VEVENT',
  'UID:class',
  'DTSTART:${day}T${hour.toString().padLeft(2, '0')}0000',
  'DTEND:${day}T${(hour + 1).toString().padLeft(2, '0')}0000',
  'SUMMARY:$title',
  if (rule != null) 'RRULE:$rule',
  'END:VEVENT\n',
].join('\n');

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
