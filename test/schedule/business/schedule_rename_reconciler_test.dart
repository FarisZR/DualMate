import 'package:dualmate/schedule/business/schedule_rename_reconciler.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/model/timetable_configuration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final reconciler = ScheduleRenameReconciler();
  final now = DateTime(2026, 12, 7, 8);
  final tue9 = DateTime(2026, 12, 8, 9);
  final tue13 = DateTime(2026, 12, 8, 13);
  final thu14 = DateTime(2026, 12, 10, 14);

  TimetableConfiguration config(
    String id,
    Set<String> exceptions, {
    bool includeAll = false,
  }) => TimetableConfiguration(
    id: id,
    label: id,
    type: ScheduleSourceType.Rapla,
    value: 'https://rapla.example/$id',
    includeAll: includeAll,
    exceptions: exceptions,
  );

  ScheduleEntry entry(
    String title,
    DateTime start, {
    String sourceId = 'rapla:b6',
    ScheduleEntryType type = ScheduleEntryType.Class,
    String? uid,
  }) => ScheduleEntry(
    sourceIdentity: sourceId,
    title: title,
    start: start,
    end: start.add(const Duration(hours: 2)),
    details: '',
    professor: '',
    room: 'E001',
    type: type,
    externalId: uid,
  );

  group('ScheduleRenameReconciler', () {
    test(
      'auto-keeps when trailing DHBW class code is removed even if moved',
      () {
        final result = reconciler.reconcile(
          sources: [
            config('rapla:b6', {'Klausur Netztechnik  KA-TINF25B6'}),
          ],
          previous: Schedule.fromList([
            entry(
              'Klausur Netztechnik  KA-TINF25B6',
              tue9,
              type: ScheduleEntryType.Exam,
            ),
          ]),
          updated: Schedule.fromList([
            entry('Klausur Netztechnik', thu14, type: ScheduleEntryType.Exam),
          ]),
          now: now,
        );
        expect(result.autoKept.map((e) => '${e.oldTitle}->${e.newTitle}'), [
          'Klausur Netztechnik  KA-TINF25B6->Klausur Netztechnik',
        ]);
        expect(result.uncertain, isEmpty);
      },
    );

    test(
      'auto-keeps same-slot typo fix and suffix edit across event types',
      () {
        final result = reconciler.reconcile(
          sources: [
            config('rapla:b6', {
              'Klausur Webengineeering III',
              'Verteilte Systeme',
            }),
          ],
          previous: Schedule.fromList([
            entry(
              'Klausur Webengineeering III',
              tue9,
              type: ScheduleEntryType.Exam,
            ),
            entry('Verteilte Systeme', tue13, type: ScheduleEntryType.Online),
          ]),
          updated: Schedule.fromList([
            entry(
              'Klausur Webengineering III',
              tue9,
              type: ScheduleEntryType.Exam,
            ),
            entry(
              'Verteilte Systeme (Tutorium)',
              tue13,
              type: ScheduleEntryType.Online,
            ),
          ]),
          now: now,
        );
        expect(
          result.autoKept.map((e) => '${e.oldTitle}->${e.newTitle}'),
          unorderedEquals([
            'Klausur Webengineeering III->Klausur Webengineering III',
            'Verteilte Systeme->Verteilte Systeme (Tutorium)',
          ]),
        );
        expect(result.uncertain, isEmpty);
      },
    );

    test('auto-keeps when iCal UID matches despite full rewrite and move', () {
      final result = reconciler.reconcile(
        sources: [
          config('ical:b6', {'Old Seminar Title'}),
        ],
        previous: Schedule.fromList([
          entry(
            'Old Seminar Title',
            tue9,
            sourceId: 'ical:b6',
            uid: 'uid-123@dhbw.de',
          ),
        ]),
        updated: Schedule.fromList([
          entry(
            'Completely Different Name',
            thu14,
            sourceId: 'ical:b6',
            uid: 'uid-123@dhbw.de',
          ),
        ]),
        now: now,
      );
      expect(result.autoKept.single.newTitle, 'Completely Different Name');
      expect(result.uncertain, isEmpty);
    });

    test(
      'flags uncertain rename on same-slot rewrite or moved similar title',
      () {
        final result = reconciler.reconcile(
          sources: [
            config('rapla:b6', {'Software Engineering', 'Netztechnik B6'}),
          ],
          previous: Schedule.fromList([
            entry('Software Engineering', tue9),
            entry('Netztechnik B6', tue13),
          ]),
          updated: Schedule.fromList([
            entry('SWE Projektblock', tue9),
            entry('Netztechnik (Nachholtermin)', thu14),
          ]),
          now: now,
        );
        expect(result.autoKept, isEmpty);
        expect(
          result.uncertain.map((e) => '${e.oldTitle}->${e.newTitle}'),
          unorderedEquals([
            'Software Engineering->SWE Projektblock',
            'Netztechnik B6->Netztechnik (Nachholtermin)',
          ]),
        );
      },
    );

    test('does not match unrelated exams sharing only stop words', () {
      final result = reconciler.reconcile(
        sources: [
          config('rapla:b6', {'Klausur Netztechnik'}),
        ],
        previous: Schedule.fromList([
          entry('Klausur Netztechnik', tue9, type: ScheduleEntryType.Exam),
        ]),
        updated: Schedule.fromList([
          entry('Klausur Statistik', thu14, type: ScheduleEntryType.Exam),
        ]),
        now: now,
      );
      expect(result.isEmpty, isTrue);
    });

    test('respects dismissed keys and isolates sources', () {
      final result = reconciler.reconcile(
        sources: [
          config('rapla:a', {'Klausur Netztechnik  KA-TINF25B6'}),
          config('rapla:b', {'Algorithmen'}),
        ],
        previous: Schedule.fromList([
          entry(
            'Klausur Netztechnik  KA-TINF25B6',
            tue9,
            sourceId: 'rapla:a',
            type: ScheduleEntryType.Exam,
          ),
          entry('Algorithmen', tue13, sourceId: 'rapla:b'),
        ]),
        updated: Schedule.fromList([
          entry(
            'Klausur Netztechnik',
            tue9,
            sourceId: 'rapla:a',
            type: ScheduleEntryType.Exam,
          ),
          entry('Algorithmen II', tue13, sourceId: 'rapla:a'),
        ]),
        dismissedKeys: {
          (
            'rapla:a',
            'Klausur Netztechnik  KA-TINF25B6',
            'Klausur Netztechnik',
          ),
        },
        now: now,
      );
      expect(result.isEmpty, isTrue);
    });

    test(
      'blacklist primary silently follows high-confidence hidden rename only',
      () {
        final result = reconciler.reconcile(
          sources: [
            config('rapla:main', {
              'Wahlfach Robotik  KA-TINF25B4',
              'Wahlfach Musik',
            }, includeAll: true),
          ],
          previous: Schedule.fromList([
            entry(
              'Wahlfach Robotik  KA-TINF25B4',
              tue9,
              sourceId: 'rapla:main',
            ),
            entry('Wahlfach Musik', tue13, sourceId: 'rapla:main'),
          ]),
          updated: Schedule.fromList([
            entry('Wahlfach Robotik', tue9, sourceId: 'rapla:main'),
            entry('Completely New Class', tue13, sourceId: 'rapla:main'),
          ]),
          now: now,
        );
        expect(result.autoApplied.single.newTitle, 'Wahlfach Robotik');
        expect(result.autoApplied.single.included, isFalse);
        expect(result.autoKept, isEmpty);
        expect(result.uncertain, isEmpty);
      },
    );

    test('matches UID before title heuristics and rejects conflicting UIDs, class codes, or Class-to-Exam', () {
      final result = reconciler.reconcile(
        sources: [
          config('ical:b6', {
            'Datenbanken Gruppe A',
            'Klausur Netztechnik  KA-TINF25B6',
            'Algorithms',
            'Betriebssysteme',
            'Mathe I',
          }),
        ],
        previous: Schedule.fromList([
          entry(
            'Datenbanken Gruppe A',
            tue9,
            sourceId: 'ical:b6',
            uid: 'uid-a',
          ),
          entry(
            'Klausur Netztechnik  KA-TINF25B6',
            tue13,
            sourceId: 'ical:b6',
            type: ScheduleEntryType.Exam,
          ),
          entry(
            'Algorithms',
            DateTime(2026, 12, 7, 9),
            sourceId: 'ical:b6',
            uid: 'uid-mon',
          ),
          entry(
            'Algorithms',
            DateTime(2026, 12, 10, 9),
            sourceId: 'ical:b6',
            uid: 'uid-thu',
          ),
          entry(
            'Betriebssysteme',
            DateTime(2026, 12, 9, 9),
            sourceId: 'ical:b6',
            type: ScheduleEntryType.Class,
          ),
          entry(
            'Mathe I',
            DateTime(2026, 12, 7, 13),
            sourceId: 'ical:b6',
            uid: 'shared-uid',
          ),
          entry(
            'Mathe II',
            DateTime(2026, 12, 8, 13),
            sourceId: 'ical:b6',
            uid: 'shared-uid',
          ),
        ]),
        updated: Schedule.fromList([
          entry(
            'Datenbanken Gruppe B',
            tue9,
            sourceId: 'ical:b6',
            uid: 'uid-b',
          ),
          entry(
            'Klausur Netztechnik  KA-TINF25B5',
            tue13,
            sourceId: 'ical:b6',
            type: ScheduleEntryType.Exam,
          ),
          entry(
            'Algorithms & Data Structures',
            DateTime(2026, 12, 7, 9),
            sourceId: 'ical:b6',
            uid: 'uid-mon',
          ),
          entry(
            'Algorithms',
            DateTime(2026, 12, 11, 9),
            sourceId: 'ical:b6',
            uid: 'uid-thu',
          ),
          entry(
            'Klausur Betriebssysteme',
            DateTime(2026, 12, 9, 9),
            sourceId: 'ical:b6',
            type: ScheduleEntryType.Exam,
          ),
          entry(
            'Mathe II',
            DateTime(2026, 12, 8, 13),
            sourceId: 'ical:b6',
            uid: 'shared-uid',
          ),
        ]),
        now: now,
      );
      expect(result.autoKept.map((e) => '${e.oldTitle}->${e.newTitle}'), [
        'Algorithms->Algorithms & Data Structures',
      ]);
      expect(result.uncertain, isEmpty);
    });
  });
}
