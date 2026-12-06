import 'package:dualmate/schedule/business/schedule_rename_reconciler.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/model/timetable_configuration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final reconciler = ScheduleRenameReconciler();
  final now = DateTime(2026, 12, 7, 8, 0);

  TimetableConfiguration whitelist(String id, Set<String> selected) =>
      TimetableConfiguration(
        id: id,
        label: id,
        type: ScheduleSourceType.Rapla,
        value: 'https://rapla.example/$id',
        includeAll: false,
        exceptions: selected,
      );

  TimetableConfiguration blacklist(String id, Set<String> hidden) =>
      TimetableConfiguration(
        id: id,
        label: id,
        type: ScheduleSourceType.Rapla,
        value: 'https://rapla.example/$id',
        includeAll: true,
        exceptions: hidden,
      );

  ScheduleEntry entry({
    required String sourceId,
    required String title,
    required DateTime start,
    DateTime? end,
    ScheduleEntryType type = ScheduleEntryType.Class,
    String? externalId,
    String room = 'E001',
  }) => ScheduleEntry(
    sourceIdentity: sourceId,
    title: title,
    start: start,
    end: end ?? start.add(const Duration(hours: 2)),
    details: '',
    professor: '',
    room: room,
    type: type,
    externalId: externalId,
  );

  group('ScheduleRenameReconciler', () {
    test(
      'auto-keeps when trailing DHBW class code is removed (even if moved)',
      () {
        final source = whitelist('rapla:b6', {
          'Klausur Netztechnik  KA-TINF25B6',
        });
        final result = reconciler.reconcile(
          sources: [source],
          previous: Schedule.fromList([
            entry(
              sourceId: 'rapla:b6',
              title: 'Klausur Netztechnik  KA-TINF25B6',
              start: DateTime(2026, 12, 8, 9),
              type: ScheduleEntryType.Exam,
            ),
          ]),
          updated: Schedule.fromList([
            entry(
              sourceId: 'rapla:b6',
              title: 'Klausur Netztechnik',
              start: DateTime(2026, 12, 10, 14),
              type: ScheduleEntryType.Exam,
            ),
          ]),
          now: now,
        );

        expect(result.autoKept, hasLength(1));
        expect(
          result.autoKept.single.oldTitle,
          'Klausur Netztechnik  KA-TINF25B6',
        );
        expect(result.autoKept.single.newTitle, 'Klausur Netztechnik');
        expect(result.uncertain, isEmpty);
      },
    );

    test(
      'auto-keeps same-slot typo fix and suffix edit across all event types',
      () {
        final source = whitelist('rapla:b6', {
          'Klausur Webengineeering III',
          'Verteilte Systeme',
        });
        final result = reconciler.reconcile(
          sources: [source],
          previous: Schedule.fromList([
            entry(
              sourceId: 'rapla:b6',
              title: 'Klausur Webengineeering III',
              start: DateTime(2026, 12, 8, 9),
              type: ScheduleEntryType.Exam,
            ),
            entry(
              sourceId: 'rapla:b6',
              title: 'Verteilte Systeme',
              start: DateTime(2026, 12, 9, 13),
              type: ScheduleEntryType.Online,
            ),
          ]),
          updated: Schedule.fromList([
            entry(
              sourceId: 'rapla:b6',
              title: 'Klausur Webengineering III',
              start: DateTime(2026, 12, 8, 9),
              type: ScheduleEntryType.Exam,
            ),
            entry(
              sourceId: 'rapla:b6',
              title: 'Verteilte Systeme (Tutorium)',
              start: DateTime(2026, 12, 9, 13),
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

    test(
      'auto-keeps when iCal externalId matches despite full rewrite and move',
      () {
        final source = whitelist('ical:b6', {'Old Seminar Title'});
        final result = reconciler.reconcile(
          sources: [source],
          previous: Schedule.fromList([
            entry(
              sourceId: 'ical:b6',
              title: 'Old Seminar Title',
              start: DateTime(2026, 12, 8, 9),
              externalId: 'uid-123@dhbw.de',
            ),
          ]),
          updated: Schedule.fromList([
            entry(
              sourceId: 'ical:b6',
              title: 'Completely Different Name',
              start: DateTime(2026, 12, 11, 15),
              externalId: 'uid-123@dhbw.de',
            ),
          ]),
          now: now,
        );

        expect(result.autoKept, hasLength(1));
        expect(result.autoKept.single.newTitle, 'Completely Different Name');
        expect(result.uncertain, isEmpty);
      },
    );

    test('flags uncertain rename when same slot has a completely new title for any event type', () {
      final source = whitelist('rapla:b6', {'Software Engineering'});
      final result = reconciler.reconcile(
        sources: [source],
        previous: Schedule.fromList([
          entry(
            sourceId: 'rapla:b6',
            title: 'Software Engineering',
            start: DateTime(2026, 12, 8, 9),
            type: ScheduleEntryType.Class,
          ),
        ]),
        updated: Schedule.fromList([
          entry(
            sourceId: 'rapla:b6',
            title: 'SWE Projektblock',
            start: DateTime(2026, 12, 8, 9),
            type: ScheduleEntryType.Class,
          ),
        ]),
        now: now,
      );

      expect(result.autoKept, isEmpty);
      expect(result.uncertain, hasLength(1));
      expect(result.uncertain.single.oldTitle, 'Software Engineering');
      expect(result.uncertain.single.newTitle, 'SWE Projektblock');
    });

    test(
      'flags uncertain rename when a similar-titled event moves to another day',
      () {
        final source = whitelist('rapla:b6', {'Netztechnik B6'});
        final result = reconciler.reconcile(
          sources: [source],
          previous: Schedule.fromList([
            entry(
              sourceId: 'rapla:b6',
              title: 'Netztechnik B6',
              start: DateTime(2026, 12, 8, 9),
              type: ScheduleEntryType.Class,
            ),
          ]),
          updated: Schedule.fromList([
            entry(
              sourceId: 'rapla:b6',
              title: 'Netztechnik (Nachholtermin)',
              start: DateTime(2026, 12, 10, 14),
              type: ScheduleEntryType.Class,
            ),
          ]),
          now: now,
        );

        expect(result.autoKept, isEmpty);
        expect(result.uncertain, hasLength(1));
        expect(result.uncertain.single.newTitle, 'Netztechnik (Nachholtermin)');
      },
    );

    test(
      'does not falsely match unrelated exams sharing only the word Klausur',
      () {
        final source = whitelist('rapla:b6', {'Klausur Netztechnik'});
        final result = reconciler.reconcile(
          sources: [source],
          previous: Schedule.fromList([
            entry(
              sourceId: 'rapla:b6',
              title: 'Klausur Netztechnik',
              start: DateTime(2026, 12, 8, 9),
              type: ScheduleEntryType.Exam,
            ),
          ]),
          updated: Schedule.fromList([
            entry(
              sourceId: 'rapla:b6',
              title: 'Klausur Statistik',
              start: DateTime(2026, 12, 10, 14),
              type: ScheduleEntryType.Exam,
            ),
          ]),
          now: now,
        );

        expect(result.isEmpty, isTrue);
      },
    );

    test('respects dismissed keys and isolates sources', () {
      final sourceA = whitelist('rapla:a', {
        'Klausur Netztechnik  KA-TINF25B6',
      });
      final sourceB = whitelist('rapla:b', {'Algorithmen'});
      final result = reconciler.reconcile(
        sources: [sourceA, sourceB],
        previous: Schedule.fromList([
          entry(
            sourceId: 'rapla:a',
            title: 'Klausur Netztechnik  KA-TINF25B6',
            start: DateTime(2026, 12, 8, 9),
            type: ScheduleEntryType.Exam,
          ),
          entry(
            sourceId: 'rapla:b',
            title: 'Algorithmen',
            start: DateTime(2026, 12, 8, 13),
          ),
        ]),
        updated: Schedule.fromList([
          entry(
            sourceId: 'rapla:a',
            title: 'Klausur Netztechnik',
            start: DateTime(2026, 12, 8, 9),
            type: ScheduleEntryType.Exam,
          ),
          // Same slot as Algorithmen, but belongs to sourceA, not sourceB.
          entry(
            sourceId: 'rapla:a',
            title: 'Algorithmen II',
            start: DateTime(2026, 12, 8, 13),
          ),
        ]),
        dismissedKeys: {
          ('rapla:a', 'Klausur Netztechnik  KA-TINF25B6', 'Klausur Netztechnik'),
        },
        now: now,
      );

      expect(result.isEmpty, isTrue);
    });

    test(
      'blacklist primary silently follows high-confidence hidden rename only',
      () {
        final primary = blacklist('rapla:main', {
          'Wahlfach Robotik  KA-TINF25B4',
          'Wahlfach Musik',
        });
        final result = reconciler.reconcile(
          sources: [primary],
          previous: Schedule.fromList([
            entry(
              sourceId: 'rapla:main',
              title: 'Wahlfach Robotik  KA-TINF25B4',
              start: DateTime(2026, 12, 8, 9),
            ),
            entry(
              sourceId: 'rapla:main',
              title: 'Wahlfach Musik',
              start: DateTime(2026, 12, 8, 13),
            ),
          ]),
          updated: Schedule.fromList([
            entry(
              sourceId: 'rapla:main',
              title: 'Wahlfach Robotik',
              start: DateTime(2026, 12, 8, 9),
            ),
            entry(
              sourceId: 'rapla:main',
              title: 'Completely New Class',
              start: DateTime(2026, 12, 8, 13),
            ),
          ]),
          now: now,
        );

        expect(result.autoApplied, hasLength(1));
        expect(result.autoApplied.single.newTitle, 'Wahlfach Robotik');
        expect(result.autoApplied.single.included, isFalse);
        expect(result.autoKept, isEmpty);
        expect(result.uncertain, isEmpty);
      },
    );

    test('matches known UID before same-title heuristics and rejects conflicting UIDs or class codes', () {
      final source = whitelist('ical:b6', {
        'Datenbanken Gruppe A',
        'Klausur Netztechnik  KA-TINF25B6',
        'Algorithms',
      });
      final result = reconciler.reconcile(
        sources: [source],
        previous: Schedule.fromList([
          // Different UID at same slot -> must NOT match.
          entry(
            sourceId: 'ical:b6',
            title: 'Datenbanken Gruppe A',
            start: DateTime(2026, 12, 8, 9),
            externalId: 'uid-group-a',
          ),
          // Different trailing class code -> must NOT auto-follow.
          entry(
            sourceId: 'ical:b6',
            title: 'Klausur Netztechnik  KA-TINF25B6',
            start: DateTime(2026, 12, 8, 13),
            type: ScheduleEntryType.Exam,
          ),
          // Monday renamed with known UID while Thursday moved to Friday.
          entry(
            sourceId: 'ical:b6',
            title: 'Algorithms',
            start: DateTime(2026, 12, 7, 9),
            externalId: 'uid-mon',
          ),
          entry(
            sourceId: 'ical:b6',
            title: 'Algorithms',
            start: DateTime(2026, 12, 10, 9),
            externalId: 'uid-thu',
          ),
        ]),
        updated: Schedule.fromList([
          entry(
            sourceId: 'ical:b6',
            title: 'Datenbanken Gruppe B',
            start: DateTime(2026, 12, 8, 9),
            externalId: 'uid-group-b',
          ),
          entry(
            sourceId: 'ical:b6',
            title: 'Klausur Netztechnik  KA-TINF25B5',
            start: DateTime(2026, 12, 8, 13),
            type: ScheduleEntryType.Exam,
          ),
          entry(
            sourceId: 'ical:b6',
            title: 'Algorithms & Data Structures',
            start: DateTime(2026, 12, 7, 9),
            externalId: 'uid-mon',
          ),
          entry(
            sourceId: 'ical:b6',
            title: 'Algorithms',
            start: DateTime(2026, 12, 11, 9),
            externalId: 'uid-thu',
          ),
        ]),
        now: now,
      );

      expect(result.autoKept.map((e) => '${e.oldTitle}->${e.newTitle}'), [
        'Algorithms->Algorithms & Data Structures',
      ]);
      expect(result.uncertain, isEmpty);
    });

    test('rejects Class-to-Exam replacements and matches repeated UIDs by exact slot first', () {
      final source = whitelist('ical:b6', {'Netztechnik', 'Mathe I'});
      final result = reconciler.reconcile(
        sources: [source],
        previous: Schedule.fromList([
          // Lecture replaced by an exam in the same slot -> incompatible type.
          entry(
            sourceId: 'ical:b6',
            title: 'Netztechnik',
            start: DateTime(2026, 12, 8, 9),
            type: ScheduleEntryType.Class,
          ),
          // Repeated UID: Monday disappeared, Tuesday stayed unchanged.
          entry(
            sourceId: 'ical:b6',
            title: 'Mathe I',
            start: DateTime(2026, 12, 7, 13),
            externalId: 'shared-uid',
          ),
          entry(
            sourceId: 'ical:b6',
            title: 'Mathe II',
            start: DateTime(2026, 12, 8, 13),
            externalId: 'shared-uid',
          ),
        ]),
        updated: Schedule.fromList([
          entry(
            sourceId: 'ical:b6',
            title: 'Klausur Netztechnik',
            start: DateTime(2026, 12, 8, 9),
            type: ScheduleEntryType.Exam,
          ),
          entry(
            sourceId: 'ical:b6',
            title: 'Mathe II',
            start: DateTime(2026, 12, 8, 13),
            externalId: 'shared-uid',
          ),
        ]),
        now: now,
      );

      expect(result.isEmpty, isTrue);
    });
  });
}
