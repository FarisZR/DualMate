import 'package:dualmate/common/logging/sentry_scrubber.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/ical/ical_parser.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentry/sentry.dart';

void main() {
  test(
    'an expired unsupported recurrence leaves current coverage complete',
    () {
      final result = _parse([
        _event([
          'UID:historical',
          'DTSTART:20200101T100000Z',
          'DTEND:20200101T110000Z',
          'RRULE:FREQ=DAILY;BYHOUR=10;UNTIL=20200104T100000Z',
        ]),
        _event([
          'DTSTART:20261202T090000Z',
          'DTEND:20261202T100000Z',
          'SUMMARY:Current lab',
        ]),
      ]);

      expect(result.isComplete, isTrue);
      expect(result.affectsRequestedSchedule, isFalse);
      expect(result.errors, hasLength(1));
      expect(result.errors.single.shouldReport, isTrue);
      expect(result.schedule.entries.single.title, 'Current lab');
    },
  );

  test('unsupported recurrence can overlap the query after UNTIL', () {
    final result = _parse([
      _event([
        'UID:ongoing',
        'DTSTART:20261128T230000Z',
        'DURATION:PT2H',
        'RRULE:FREQ=DAILY;BYHOUR=23;UNTIL=20261130T230000Z',
      ]),
    ]);

    expect(result.isComplete, isFalse);
    expect(result.affectsRequestedSchedule, isTrue);
  });

  for (final (label, lines) in [
    ('impossible date', ['DTSTART:20260230T090000Z', 'DURATION:PT1H']),
    ('negative duration', ['DTSTART:20261202T090000Z', 'DURATION:-PT1H']),
    (
      'inverted timed span',
      ['DTSTART:20261202T090000Z', 'DTEND:20261202T080000Z'],
    ),
    (
      'inverted date span',
      ['DTSTART;VALUE=DATE:20261203', 'DTEND;VALUE=DATE:20261202'],
    ),
  ]) {
    test('$label cannot become an authoritative event', () {
      final result = _parse([_event(lines)], from: DateTime.utc(2026, 1));

      expect(result.isComplete, isFalse);
      expect(result.schedule.entries, isEmpty);
    });
  }

  for (final rule in [
    'FREQ=YEARLY;BYMONTH=13',
    'FREQ=WEEKLY;BYMONTHDAY=2',
    'FREQ=MONTHLY;BYDAY=0WE',
    'FREQ=MONTHLY;BYDAY=WE;BYSETPOS=367',
    'FREQ=DAILY;COUNT=3;INTERVAL',
    'FREQ=DAILY;INTERVAL=oops',
    'FREQ=YEARLY;BYWEEKNO=20',
  ]) {
    test('$rule does not produce authoritative occurrences', () {
      final result = _parse([
        _event([
          'UID:invalid-rule',
          'DTSTART:20261202T090000Z',
          'DURATION:PT1H',
          'RRULE:$rule',
        ]),
      ]);

      expect(result.isComplete, isFalse);
      expect(
        result.schedule.entries.single.start.toUtc(),
        DateTime.utc(2026, 12, 2, 9),
      );
    });
  }

  test('fall-back recurrence uses the first instant for UTC exclusions', () {
    final lines = [
      'UID:night-lab',
      'DTSTART;TZID=Europe/Berlin:20261024T023000',
      'DURATION:PT1H',
      'RRULE:FREQ=DAILY;COUNT=3',
    ];
    final from = DateTime.utc(2026, 10, 25);
    final to = DateTime.utc(2026, 10, 26);
    final included = _parse([_event(lines)], from: from, to: to);
    final excluded = _parse(
      [
        _event([...lines, 'EXDATE:20261025T003000Z']),
      ],
      from: from,
      to: to,
    );

    expect(included.isComplete, isTrue);
    expect(
      included.schedule.entries.single.start.toUtc(),
      DateTime.utc(2026, 10, 25, 0, 30),
    );
    expect(excluded.isComplete, isTrue);
    expect(excluded.schedule.entries, isEmpty);
  });

  test('a feed-defined fixed offset overrides a matching database TZID', () {
    final result = _parse([
      'BEGIN:VTIMEZONE\r\nTZID:Europe/Berlin\r\nBEGIN:STANDARD\r\n'
          'DTSTART:19700101T000000\r\nTZOFFSETFROM:+0300\r\n'
          'TZOFFSETTO:+0300\r\nEND:STANDARD\r\nEND:VTIMEZONE',
      _event(['DTSTART;TZID=Europe/Berlin:20261202T090000', 'DURATION:PT1H']),
    ]);

    expect(result.isComplete, isTrue);
    expect(
      result.schedule.entries.single.start.toUtc(),
      DateTime.utc(2026, 12, 2, 6),
    );
  });

  test('malformed TZID parameters make coverage incomplete', () {
    final result = _parse([
      _event([
        'UID:bad-exclusion',
        'DTSTART;TZID=Europe/Berlin:20261202T090000',
        'DURATION:PT1H',
        'RRULE:FREQ=WEEKLY;COUNT=2',
        'EXDATE;TZID:20261209T090000',
      ]),
    ]);

    expect(result.isComplete, isFalse);
  });

  test('records useful parser diagnostics without private calendar text', () {
    final result = _parse([
      _event([
        'UID:bad-event',
        'DTSTART:20261201T090000Z',
        'DTEND:invalid',
        'SUMMARY:Private appointment with Alice https://example.test/appointment',
      ]),
      _event([
        'UID:bad-rule',
        'DTSTART:20261201T090000Z',
        'DURATION:PT1H',
        'RRULE:FREQ=DAILY;X-SECRET=Private appointment with Bob bob@example.test',
      ]),
      _event([
        'DTSTART;TZID="Private appointment with Carol carol@example.test":20261201T090000',
        'DURATION:PT1H',
      ]),
      _event([
        'DTSTART:20261202T090000Z',
        'DURATION:PT1H',
        'SUMMARY:Regular lab',
      ]),
    ]);

    expect(result.isComplete, isFalse);
    expect(result.errors.map((error) => error.object), [
      'Unreadable DTEND',
      'Unknown time zone',
      'Unsupported recurrence rule',
    ]);
    final event = scrubSentryEvent(
      SentryEvent(
        exceptions: [
          for (final error in result.errors)
            SentryException(
              type: 'StateError',
              value: StateError('Schedule parse error: ${error.object}')
                  .toString(),
            ),
        ],
      ),
      Hint(),
    );
    expect(event!.exceptions, hasLength(3));
    expect(
      event.exceptions!.map((error) => error.value).join(' '),
      isNot(contains('Private appointment')),
    );
    expect(result.schedule.entries.last.title, 'Regular lab');
  });
}

ScheduleQueryResult _parse(
  List<String> contents, {
  DateTime? from,
  DateTime? to,
}) => IcalParser().parseIcal(
  ['BEGIN:VCALENDAR', 'VERSION:2.0', ...contents, 'END:VCALENDAR'].join('\r\n'),
  from: from ?? DateTime.utc(2026, 12),
  to: to ?? DateTime.utc(2026, 12, 31),
);

String _event(List<String> lines) =>
    ['BEGIN:VEVENT', ...lines, 'END:VEVENT'].join('\r\n');
