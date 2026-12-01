import 'dart:io';

import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/service/ical/ical_parser.dart';
import 'package:flutter_test/flutter_test.dart';

String _calendar(String events) =>
    'BEGIN:VCALENDAR\r\nVERSION:2.0\r\n$events\r\nEND:VCALENDAR\r\n';

String _event(List<String> lines) =>
    ['BEGIN:VEVENT', ...lines, 'END:VEVENT'].join('\r\n');

void main() {
  final parser = IcalParser();

  group('audit feed', () {
    late List<ScheduleEntry> entries;

    setUpAll(() async {
      final ics = await File(
        '${Directory.current.path}/test/schedule/service/ical/file_resources/qa_audit.ics',
      ).readAsString();
      entries = parser
          .parseIcal(ics, from: DateTime(2026, 11, 1), to: DateTime(2027, 4, 1))
          .schedule
          .entries;
    });

    test('expands the weekly recurring class to all 12 occurrences', () {
      final recurring = entries
          .where((e) => e.title == 'QA Recurring Wednesday')
          .toList();
      expect(recurring, hasLength(12));
      expect(
        recurring.map((e) => e.start.toUtc()),
        contains(DateTime.utc(2027, 1, 6, 11)),
      );
      expect(recurring.last.start.toUtc(), DateTime.utc(2027, 2, 17, 11));
    });

    test('keeps the date-only workshop', () {
      final workshop = entries.singleWhere(
        (e) => e.title == 'QA All-day workshop',
      );
      expect(workshop.start, DateTime(2026, 12, 3, 8));
      expect(workshop.end, DateTime(2026, 12, 3, 18));
    });

    test('converts UTC events to the device zone', () {
      final event = entries.singleWhere((e) => e.title == 'QA Tuesday week 0');
      expect(event.start, DateTime.utc(2026, 12, 1, 9).toLocal());
      expect(event.end, DateTime.utc(2026, 12, 1, 10).toLocal());
    });
  });

  test('a TZID event keeps its wall-clock time in that zone', () {
    final result = parser.parseIcal(
      _calendar(
        _event([
          'UID:tz@test',
          'DTSTART;TZID=Europe/Berlin:20260706T090000',
          'DTEND;TZID="Europe/Berlin":20260706T103000',
          'SUMMARY:Berlin summer class',
        ]),
      ),
    );
    final entry = result.schedule.entries.single;
    // CEST is UTC+2.
    expect(entry.start, DateTime.utc(2026, 7, 6, 7).toLocal());
    expect(entry.end, DateTime.utc(2026, 7, 6, 8, 30).toLocal());
  });

  test('a weekly Berlin class stays at 09:00 across the DST change', () {
    final result = parser.parseIcal(
      _calendar(
        _event([
          'UID:dst@test',
          'DTSTART;TZID=Europe/Berlin:20261019T090000',
          'DTEND;TZID=Europe/Berlin:20261019T100000',
          'RRULE:FREQ=WEEKLY;COUNT=3',
          'SUMMARY:Across DST',
        ]),
      ),
    );
    final utcStarts = result.schedule.entries.map((e) => e.start.toUtc());
    expect(utcStarts, [
      DateTime.utc(2026, 10, 19, 7),
      DateTime.utc(2026, 10, 26, 8),
      DateTime.utc(2026, 11, 2, 8),
    ]);
  });

  test('BYDAY, INTERVAL, UNTIL, EXDATE and overrides are honoured', () {
    final result = parser.parseIcal(
      _calendar(
        [
          _event([
            'UID:series@test',
            'DTSTART:20261130T080000',
            'DTEND:20261130T093000',
            'RRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,TH;UNTIL=20261231T235959',
            'EXDATE:20261203T080000',
            'SUMMARY:Lab',
          ]),
          _event([
            'UID:series@test',
            'RECURRENCE-ID:20261214T080000',
            'DTSTART:20261214T120000',
            'DTEND:20261214T133000',
            'SUMMARY:Lab (moved)',
          ]),
          _event([
            'UID:series@test',
            'RECURRENCE-ID:20261228T080000',
            'STATUS:CANCELLED',
            'DTSTART:20261228T080000',
            'DTEND:20261228T093000',
            'SUMMARY:Lab',
          ]),
        ].join('\r\n'),
      ),
    );
    final starts = result.schedule.entries.map((e) => e.start).toList()..sort();
    expect(starts, [
      DateTime(2026, 11, 30, 8),
      // Dec 3 excluded, Dec 7/10 skipped by INTERVAL=2.
      DateTime(2026, 12, 14, 12),
      DateTime(2026, 12, 17, 8),
      // Dec 28 cancelled.
      DateTime(2026, 12, 31, 8),
    ]);
    expect(
      result.schedule.entries
          .singleWhere((e) => e.start == DateTime(2026, 12, 14, 12))
          .title,
      'Lab (moved)',
    );
  });

  test('monthly rules with ordinal weekdays and month days', () {
    final result = parser.parseIcal(
      _calendar(
        [
          _event([
            'UID:m1@test',
            'DTSTART:20260105T100000',
            'DTEND:20260105T110000',
            'RRULE:FREQ=MONTHLY;BYDAY=1MO;COUNT=3',
            'SUMMARY:First Monday',
          ]),
          _event([
            'UID:m2@test',
            'DTSTART:20260131T100000',
            'DTEND:20260131T110000',
            'RRULE:FREQ=MONTHLY;BYMONTHDAY=-1;COUNT=3',
            'SUMMARY:Last day',
          ]),
        ].join('\r\n'),
      ),
    );
    List<DateTime> startsOf(String title) => result.schedule.entries
        .where((e) => e.title == title)
        .map((e) => e.start)
        .toList();
    expect(startsOf('First Monday'), [
      DateTime(2026, 1, 5, 10),
      DateTime(2026, 2, 2, 10),
      DateTime(2026, 3, 2, 10),
    ]);
    expect(startsOf('Last day'), [
      DateTime(2026, 1, 31, 10),
      DateTime(2026, 2, 28, 10),
      DateTime(2026, 3, 31, 10),
    ]);
  });

  test('a multi-day all-day event shows on each day', () {
    final result = parser.parseIcal(
      _calendar(
        _event([
          'UID:conf@test',
          'DTSTART;VALUE=DATE:20261207',
          'DTEND;VALUE=DATE:20261210',
          'SUMMARY:Project days',
        ]),
      ),
    );
    expect(result.schedule.entries.map((e) => e.start), [
      DateTime(2026, 12, 7, 8),
      DateTime(2026, 12, 8, 8),
      DateTime(2026, 12, 9, 8),
    ]);
  });

  test('folded lines, escapes and DURATION are read', () {
    final result = parser.parseIcal(
      _calendar(
        _event([
          'UID:fold@test',
          'DTSTART:20261201T090000',
          'DURATION:PT1H30M',
          'SUMMARY:Distributed systems\\, networks',
          ' and more',
          r'LOCATION:Room A\; B',
          'DESCRIPTION:Line one\\nLine two',
        ]),
      ),
    );
    final entry = result.schedule.entries.single;
    expect(entry.title, 'Distributed systems, networksand more');
    expect(entry.room, 'Room A; B');
    expect(entry.details, 'Line one\nLine two');
    expect(entry.end, DateTime(2026, 12, 1, 10, 30));
  });

  test('a rule that cannot be interpreted keeps the import incomplete', () {
    final result = parser.parseIcal(
      _calendar(
        _event([
          'UID:odd@test',
          'DTSTART:20261201T090000',
          'DTEND:20261201T100000',
          'RRULE:FREQ=YEARLY;BYWEEKNO=20',
          'SUMMARY:Odd rule',
        ]),
      ),
    );
    expect(result.schedule.entries.single.start, DateTime(2026, 12, 1, 9));
    expect(result.isComplete, isFalse);
  });

  test('BYSETPOS picks the last weekday of each month', () {
    final result = parser.parseIcal(
      _calendar(
        _event([
          'UID:setpos@test',
          'DTSTART:20261130T090000',
          'DTEND:20261130T100000',
          'RRULE:FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1;COUNT=3',
          'SUMMARY:Last weekday',
        ]),
      ),
    );
    expect(result.isComplete, isTrue);
    expect(result.schedule.entries.map((e) => e.start), [
      DateTime(2026, 11, 30, 9),
      DateTime(2026, 12, 31, 9),
      DateTime(2027, 1, 29, 9),
    ]);
  });

  for (final (wkst, expected) in [
    ('MO', [5, 10, 19, 24]),
    ('SU', [5, 17, 19, 31]),
  ]) {
    test('WKST=$wkst follows the RFC 5545 biweekly example', () {
      final result = parser.parseIcal(
        _calendar(
          _event([
            'UID:wkst@test',
            'DTSTART:19970805T090000',
            'DTEND:19970805T100000',
            'RRULE:FREQ=WEEKLY;INTERVAL=2;COUNT=4;BYDAY=TU,SU;WKST=$wkst',
            'SUMMARY:Biweekly',
          ]),
        ),
      );
      expect(result.schedule.entries.map((e) => e.start.day), expected);
    });
  }

  test('a class in the spring-forward gap moves to the next valid time', () {
    // RFC 5545 3.3.5: a nonexistent local time uses the offset before the
    // gap, so 02:30 becomes 03:30 CEST; the series keeps every other day.
    final result = parser.parseIcal(
      _calendar(
        _event([
          'UID:gap@test',
          'DTSTART;TZID=Europe/Berlin:20270327T023000',
          'DTEND;TZID=Europe/Berlin:20270327T033000',
          'RRULE:FREQ=DAILY;COUNT=3',
          'SUMMARY:Night lab',
        ]),
      ),
    );
    expect(result.schedule.entries.map((e) => e.start.toUtc()), [
      DateTime.utc(2027, 3, 27, 1, 30),
      DateTime.utc(2027, 3, 28, 1, 30),
      DateTime.utc(2027, 3, 29, 0, 30),
    ]);
  });
  group('recurrence and time-zone boundaries', () {
    List<DateTime> starts(String events, {DateTime? from, DateTime? to}) =>
        parser
            .parseIcal(_calendar(events), from: from, to: to)
            .schedule
            .entries
            .map((e) => e.start)
            .toList();

    test('an RDATE period is reported instead of dropped', () {
      final result = parser.parseIcal(
        _calendar(
          _event([
            'UID:period@test',
            'DTSTART:20261201T090000Z',
            'DTEND:20261201T100000Z',
            'RDATE;VALUE=PERIOD:20261208T090000Z/20261208T110000Z',
            'SUMMARY:Extra session',
          ]),
        ),
      );
      expect(result.isComplete, isFalse);
    });

    test('RANGE=THISANDFUTURE marks the import incomplete', () {
      final result = parser.parseIcal(
        _calendar(
          [
            _event([
              'UID:range@test',
              'DTSTART:20261201T090000',
              'DTEND:20261201T100000',
              'RRULE:FREQ=WEEKLY;COUNT=3',
              'SUMMARY:Lab',
            ]),
            _event([
              'UID:range@test',
              'RECURRENCE-ID;RANGE=THISANDFUTURE:20261208T090000',
              'DTSTART:20261208T100000',
              'DTEND:20261208T110000',
              'SUMMARY:Lab',
            ]),
          ].join('\r\n'),
        ),
      );
      expect(result.isComplete, isFalse);
    });

    for (final (duration, elapsedHours) in [('P1D', 23), ('PT24H', 24)]) {
      test('$duration across the DST change takes $elapsedHours hours', () {
        final entry = parser
            .parseIcal(
              _calendar(
                _event([
                  'UID:duration@test',
                  'DTSTART;TZID=Europe/Berlin:20270327T120000',
                  'DURATION:$duration',
                  'SUMMARY:Field trip',
                ]),
              ),
            )
            .schedule
            .entries
            .single;
        expect(
          entry.end.difference(entry.start),
          Duration(hours: elapsedHours),
        );
      });
    }

    test('a feed-defined fixed-offset zone is honoured', () {
      final event = _event([
        'UID:campus@test',
        'DTSTART;TZID=CampusClock:20261201T090000',
        'DTEND;TZID=CampusClock:20261201T100000',
        'SUMMARY:Campus',
      ]);
      final result = parser.parseIcal(
        'BEGIN:VCALENDAR\r\nVERSION:2.0\r\n'
        'BEGIN:VTIMEZONE\r\nTZID:CampusClock\r\nBEGIN:STANDARD\r\n'
        'DTSTART:19700101T000000\r\nTZOFFSETFROM:+0200\r\n'
        'TZOFFSETTO:+0200\r\nEND:STANDARD\r\nEND:VTIMEZONE\r\n'
        '$event\r\nEND:VCALENDAR\r\n',
      );
      expect(result.isComplete, isTrue);
      expect(
        result.schedule.entries.single.start.toUtc(),
        DateTime.utc(2026, 12, 1, 7),
      );
    });

    test('a feed zone naming an IANA location is honoured', () {
      final event = _event([
        'UID:mez@test',
        'DTSTART;TZID=Mitteleuropa:20260706T090000',
        'DTEND;TZID=Mitteleuropa:20260706T100000',
        'SUMMARY:Summer',
      ]);
      final result = parser.parseIcal(
        'BEGIN:VCALENDAR\r\nVERSION:2.0\r\n'
        'BEGIN:VTIMEZONE\r\nTZID:Mitteleuropa\r\n'
        'X-LIC-LOCATION:Europe/Berlin\r\nBEGIN:STANDARD\r\n'
        'TZOFFSETTO:+0100\r\nEND:STANDARD\r\nBEGIN:DAYLIGHT\r\n'
        'TZOFFSETTO:+0200\r\nEND:DAYLIGHT\r\nEND:VTIMEZONE\r\n'
        '$event\r\nEND:VCALENDAR\r\n',
      );
      expect(result.isComplete, isTrue);
      expect(
        result.schedule.entries.single.start.toUtc(),
        DateTime.utc(2026, 7, 6, 7),
      );
    });

    test('an unresolvable TZID marks the import incomplete', () {
      final result = parser.parseIcal(
        _calendar(
          _event([
            'UID:unknown@test',
            'DTSTART;TZID=Nowhere/Clock:20261201T090000',
            'DTEND;TZID=Nowhere/Clock:20261201T100000',
            'SUMMARY:Somewhere',
          ]),
        ),
      );
      expect(result.isComplete, isFalse);
      expect(result.schedule.entries, hasLength(1));
    });

    test('an unreadable INTERVAL is rejected, not defaulted', () {
      final result = parser.parseIcal(
        _calendar(
          _event([
            'UID:interval@test',
            'DTSTART:20261201T090000',
            'DTEND:20261201T100000',
            'RRULE:FREQ=DAILY;INTERVAL=oops',
            'SUMMARY:Oops',
          ]),
        ),
      );
      expect(result.isComplete, isFalse);
      expect(result.schedule.entries, hasLength(1));
    });

    test('a DATE UNTIL ends on that calendar date', () {
      final days = starts(
        _event([
          'UID:until@test',
          'DTSTART;VALUE=DATE:20270326',
          'DTEND;VALUE=DATE:20270327',
          'RRULE:FREQ=DAILY;UNTIL=20270328',
          'SUMMARY:Block week',
        ]),
      );
      expect(days.map((d) => d.day), [26, 27, 28]);
    });

    test('a series far in the past still reaches the requested window', () {
      final result = parser.parseIcal(
        _calendar(
          _event([
            'UID:old@test',
            'DTSTART:20100101T090000',
            'DTEND:20100101T100000',
            'RRULE:FREQ=DAILY',
            'SUMMARY:Daily',
          ]),
        ),
        from: DateTime(2026, 12, 7),
        to: DateTime(2026, 12, 14),
      );
      expect(result.isComplete, isTrue);
      expect(result.schedule.entries, hasLength(7));
    });

    for (final (count, complete) in [(5000, true), (5001, false)]) {
      test(
        'a COUNT=$count series at the period limit has expected coverage',
        () {
          final result = parser.parseIcal(
            _calendar(
              _event([
                'UID:large@test',
                'DTSTART:20100101T090000',
                'DTEND:20100101T100000',
                'RRULE:FREQ=DAILY;COUNT=$count',
                'SUMMARY:Daily',
              ]),
            ),
            from: DateTime(2026, 12, 7),
            to: DateTime(2026, 12, 14),
          );
          expect(result.schedule.entries, isEmpty);
          expect(result.isComplete, complete);
        },
      );
    }

    test('yearly BYDAY covers every month', () {
      final days = starts(
        _event([
          'UID:yearly@test',
          'DTSTART:20260105T090000',
          'DTEND:20260105T100000',
          'RRULE:FREQ=YEARLY;BYDAY=MO;COUNT=6',
          'SUMMARY:Mondays',
        ]),
      );
      expect(days.last, DateTime(2026, 2, 9, 9));
    });

    test('an ordinal BYDAY intersects with BYMONTHDAY', () {
      final days = starts(
        _event([
          'UID:ordinal@test',
          'DTSTART:20260105T090000',
          'DTEND:20260105T100000',
          'RRULE:FREQ=MONTHLY;BYDAY=1MO;BYMONTHDAY=1,5,12;COUNT=2',
          'SUMMARY:First Monday on listed days',
        ]),
      );
      expect(days, [DateTime(2026, 1, 5, 9), DateTime(2026, 6, 1, 9)]);
    });

    test('RDATEs and moved occurrences outside the window are left out', () {
      final days = starts(
        [
          _event([
            'UID:window@test',
            'DTSTART:20261207T090000',
            'DTEND:20261207T100000',
            'RRULE:FREQ=WEEKLY;COUNT=2',
            'RDATE:20261220T090000',
            'SUMMARY:Lab',
          ]),
          _event([
            'UID:window@test',
            'RECURRENCE-ID:20261214T090000',
            'DTSTART:20261221T090000',
            'DTEND:20261221T100000',
            'SUMMARY:Lab moved',
          ]),
        ].join('\r\n'),
        from: DateTime(2026, 12, 7),
        to: DateTime(2026, 12, 14),
      );
      expect(days, [DateTime(2026, 12, 7, 9)]);
    });
  });
  test('a window with more occurrences than the limit is incomplete', () {
    final result = parser.parseIcal(
      _calendar(
        _event([
          'UID:many@test',
          'DTSTART:20260101T090000',
          'DTEND:20260101T100000',
          'RRULE:FREQ=DAILY',
          'SUMMARY:Daily',
        ]),
      ),
      from: DateTime(2026, 1, 1),
      to: DateTime(2032, 1, 1),
    );
    expect(result.isComplete, isFalse);
  });

  test('a series ending exactly at the occurrence limit is complete', () {
    final result = parser.parseIcal(
      _calendar(
        _event([
          'UID:at-limit@test',
          'DTSTART:20260101T090000',
          'DTEND:20260101T100000',
          'RRULE:FREQ=DAILY;COUNT=2000',
          'SUMMARY:Daily',
        ]),
      ),
      from: DateTime(2026, 1, 1),
      to: DateTime(2032, 1, 1),
    );
    expect(result.isComplete, isTrue);
    expect(result.schedule.entries, hasLength(2000));
  });

  test('the occurrence limit only counts days that overlap the window', () {
    final result = parser.parseIcal(
      _calendar(
        _event([
          'UID:at-limit-date@test',
          'DTSTART;VALUE=DATE:20260101',
          'RRULE:FREQ=DAILY;COUNT=2001',
          'SUMMARY:Daily',
        ]),
      ),
      from: DateTime(2026, 1, 2, 8),
      to: DateTime(2032, 1, 1),
    );
    expect(result.isComplete, isTrue);
    expect(result.schedule.entries, hasLength(2000));
    expect(result.schedule.entries.first.start, DateTime(2026, 1, 2, 8));
  });

  test('a window can begin during the extra hour of a fall DST event', () {
    final result = parser.parseIcal(
      _calendar(
        _event([
          'UID:fall@test',
          'DTSTART;TZID=Europe/Berlin:20261017T120000',
          'DURATION:P1D',
          'RRULE:FREQ=WEEKLY;COUNT=2',
          'SUMMARY:Field trip',
        ]),
      ),
      from: DateTime.utc(2026, 10, 25, 10, 30),
      to: DateTime.utc(2026, 10, 25, 10, 45),
    );
    expect(result.isComplete, isTrue);
    expect(
      result.schedule.entries.single.end.toUtc(),
      DateTime.utc(2026, 10, 25, 11),
    );
  });

  test('an unparseable content line keeps the calendar incomplete', () {
    final result = parser.parseIcal(
      _calendar(
        _event([
          'UID:bad-rule@test',
          'DTSTART:20261201T090000',
          'DTEND:20261201T100000',
          'RRULE FREQ=WEEKLY',
          'SUMMARY:Lab',
        ]),
      ),
    );
    expect(result.schedule.entries.single.title, 'Lab');
    expect(result.isComplete, isFalse);
  });

  for (final property in ['DTSTART', 'DTEND', 'DURATION', 'RECURRENCE-ID']) {
    test('an unreadable ${property} makes coverage incomplete', () {
      final result = parser.parseIcal(
        _calendar(
          _event([
            'UID:bad-field@test',
            if (property != 'DTSTART') 'DTSTART:20261201T090000',
            '${property}:malformed',
            'SUMMARY:Lab',
          ]),
        ),
      );
      expect(result.isComplete, isFalse);
    });
  }

  for (final property in ['RDATE', 'EXDATE']) {
    test('an unresolvable TZID on $property marks the import incomplete', () {
      final result = parser.parseIcal(
        _calendar(
          _event([
            'UID:rdate-zone@test',
            'DTSTART:20261201T090000Z',
            'DTEND:20261201T100000Z',
            'RRULE:FREQ=WEEKLY;COUNT=3',
            '$property;TZID=Nowhere/Clock:20261208T090000',
            'SUMMARY:Lab',
          ]),
        ),
      );
      expect(result.isComplete, isFalse);
    });
  }
}
