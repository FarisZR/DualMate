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
  test('a completed adjacent week removes stale overnight fallback', () async {
    String? failedSource = 'extra';
    final stack = await _withFeeds((id) {
      if (id == failedSource) return null;
      if (id != 'main' || failedSource == null) return '';
      return _event(
            'Ends at midnight',
            '20261213',
            23,
            end: '20261214T000000',
          ) +
          _event('Overnight', '20261213', 23, end: '20261214T010000');
    });
    final start = DateTime(2026, 12, 7);
    final boundary = DateTime(2026, 12, 14);
    final first = await stack.provider.getUpdatedSchedule(
      start,
      boundary,
      CancellationToken(),
    );
    expect(
      first.schedule.entries.map((entry) => entry.title),
      unorderedEquals(['Ends at midnight', 'Overnight']),
    );

    failedSource = null;
    final adjacent = await stack.provider.getUpdatedSchedule(
      boundary,
      DateTime(2026, 12, 21),
      CancellationToken(),
    );
    expect(adjacent.isComplete, isTrue);

    failedSource = 'main';
    final reopened = await stack.provider.getUpdatedSchedule(
      start,
      boundary,
      CancellationToken(),
    );
    expect(reopened.schedule.entries.single.title, 'Ends at midnight');
  });

  for (final (mainHadClass, refreshOverlap) in [
    (true, false),
    (false, false),
    (true, true),
  ]) {
    test(
      'a rotating outage retains the last complete main result '
      '(has class: $mainHadClass, overlapping refresh: $refreshOverlap)',
      () async {
        String? failedSource = 'extra';
        final stack = await _withFeeds((id) {
          if (id == failedSource) return null;
          return switch (id) {
            'main' when mainHadClass => _event('Main fresh', '20261211', 9),
            'extra' => _event('Extra fresh', '20261211', 9),
            _ => '',
          };
        });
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
          failedSource = null;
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
        failedSource = 'main';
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

String _event(
  String title,
  String day,
  int hour, {
  String? rule,
  String? end,
}) => [
  'BEGIN:VEVENT',
  'UID:class',
  'DTSTART:${day}T${hour.toString().padLeft(2, '0')}0000',
  'DTEND:${end ?? '${day}T${(hour + 1).toString().padLeft(2, '0')}0000'}',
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
