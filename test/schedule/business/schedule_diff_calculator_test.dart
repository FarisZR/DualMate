import 'package:dualmate/schedule/business/schedule_diff_calculator.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Diff detect identical schedules', () async {
    var calculator = ScheduleDiffCalculator();

    var oldSchedule = generateSchedule();
    var newSchedule = generateSchedule();

    var diff = calculator.calculateDiff(oldSchedule, newSchedule);

    expect(diff.addedEntries.length, 0);
    expect(diff.removedEntries.length, 0);
    expect(diff.updatedEntries.length, 0);
  });

  test('Diff detect removed entry', () async {
    final calculator = ScheduleDiffCalculator();

    final oldSchedule = generateSchedule();
    final newSchedule = generateSchedule();

    final removedEntry = oldSchedule.entries[0];
    newSchedule.entries.removeAt(0);

    final diff = calculator.calculateDiff(oldSchedule, newSchedule);

    expect(diff.removedEntries.length, 1);
    expect(diff.removedEntries[0], removedEntry);
    expect(diff.addedEntries.length, 0);
    expect(diff.updatedEntries.length, 0);
  });

  test('Diff detect new entry', () async {
    var calculator = ScheduleDiffCalculator();

    var oldSchedule = generateSchedule();
    var newSchedule = generateSchedule();

    var newEntry = ScheduleEntry(
      room: "Room3",
      type: ScheduleEntryType.Class,
      title: "Project management",
      professor: "Sam",
      details: "ipsum",
      start: DateTime(2020, 06, 09, 17, 00),
      end: DateTime(2020, 06, 09, 18, 00),
    );

    newSchedule.addEntry(newEntry);

    var diff = calculator.calculateDiff(oldSchedule, newSchedule);

    expect(diff.addedEntries.length, 1);
    expect(diff.addedEntries[0], newEntry);
    expect(diff.removedEntries.length, 0);
    expect(diff.updatedEntries.length, 0);
  });

  test('Diff detect changed entry (time)', () async {
    var calculator = ScheduleDiffCalculator();

    var oldSchedule = generateSchedule();
    var newSchedule = generateSchedule();

    var updatedEntry = ScheduleEntry(
      room: newSchedule.entries[0].room,
      type: newSchedule.entries[0].type,
      title: newSchedule.entries[0].title,
      professor: newSchedule.entries[0].professor,
      details: newSchedule.entries[0].details,
      start: newSchedule.entries[0].start.add(const Duration(minutes: 15)),
      end: newSchedule.entries[0].end,
    );
    newSchedule.entries[0] = updatedEntry;

    var diff = calculator.calculateDiff(oldSchedule, newSchedule);

    expect(diff.addedEntries.length, 0);
    expect(diff.removedEntries.length, 0);
    expect(diff.updatedEntries.length, 1);
    expect(diff.updatedEntries[0].properties.length, 1);
    expect(diff.updatedEntries[0].properties[0], "start");
    expect(diff.updatedEntries[0].entry, updatedEntry);
  });

  test('Diff detect changed entry (start and room)', () async {
    var calculator = ScheduleDiffCalculator();

    var oldSchedule = generateSchedule();
    var newSchedule = generateSchedule();

    var updatedEntry = ScheduleEntry(
      room: "Changed room",
      type: newSchedule.entries[0].type,
      title: newSchedule.entries[0].title,
      professor: newSchedule.entries[0].professor,
      details: newSchedule.entries[0].details,
      start: newSchedule.entries[0].start.add(const Duration(minutes: 15)),
      end: newSchedule.entries[0].end,
    );
    newSchedule.entries[0] = updatedEntry;

    var diff = calculator.calculateDiff(oldSchedule, newSchedule);

    expect(diff.addedEntries.length, 0);
    expect(diff.removedEntries.length, 0);
    expect(diff.updatedEntries.length, 1);
    expect(diff.updatedEntries[0].properties.length, 2);
    expect(diff.updatedEntries[0].properties[0], "start");
    expect(diff.updatedEntries[0].properties[1], "room");
    expect(diff.updatedEntries[0].entry, updatedEntry);
  });

  test('Diff detect two changed entries of same name (start)', () async {
    var calculator = ScheduleDiffCalculator();

    var oldSchedule = generateSchedule();
    var newSchedule = generateSchedule();

    var updatedEntry1 = ScheduleEntry(
      room: newSchedule.entries[2].room,
      type: newSchedule.entries[2].type,
      title: newSchedule.entries[2].title,
      professor: newSchedule.entries[2].professor,
      details: newSchedule.entries[2].details,
      start: newSchedule.entries[2].start.add(const Duration(minutes: 15)),
      end: newSchedule.entries[2].end,
    );
    newSchedule.entries[2] = updatedEntry1;

    var updatedEntry2 = ScheduleEntry(
      room: newSchedule.entries[3].room,
      type: newSchedule.entries[3].type,
      title: newSchedule.entries[3].title,
      professor: newSchedule.entries[3].professor,
      details: newSchedule.entries[3].details,
      start: newSchedule.entries[3].start.add(const Duration(minutes: 15)),
      end: newSchedule.entries[3].end,
    );
    newSchedule.entries[3] = updatedEntry2;

    var diff = calculator.calculateDiff(oldSchedule, newSchedule);

    expect(diff.addedEntries.length, 0);
    expect(diff.removedEntries.length, 0);
    expect(diff.updatedEntries.length, 2);
    expect(diff.updatedEntries[0].properties.length, 1);
    expect(diff.updatedEntries[0].properties[0], "start");
    expect(diff.updatedEntries[0].entry, updatedEntry1);
    expect(diff.updatedEntries[1].properties.length, 1);
    expect(diff.updatedEntries[1].properties[0], "start");
    expect(diff.updatedEntries[1].entry, updatedEntry2);
  });

  test('Diff connects auto-followed renames as updated entries', () {
    final calculator = ScheduleDiffCalculator();
    final oldEntry = ScheduleEntry(
      sourceIdentity: 'rapla:b6',
      room: 'E001',
      type: ScheduleEntryType.Exam,
      title: 'Klausur Netztechnik  KA-TINF25B6',
      professor: 'Prof. A',
      details: '',
      start: DateTime(2026, 12, 8, 9, 0),
      end: DateTime(2026, 12, 8, 11, 0),
    );
    final newEntry = oldEntry.copyWith(title: 'Klausur Netztechnik');

    final diff = calculator.calculateDiff(
      Schedule.fromList([oldEntry]),
      Schedule.fromList([newEntry]),
      renamedTitles: {
        'rapla:b6|Klausur Netztechnik  KA-TINF25B6': 'Klausur Netztechnik',
      },
    );

    expect(diff.removedEntries, isEmpty);
    expect(diff.addedEntries, isEmpty);
    expect(diff.updatedEntries, hasLength(1));
    expect(diff.updatedEntries.single.entry.title, 'Klausur Netztechnik');
    expect(diff.updatedEntries.single.properties, ['title']);
  });

  test(
    'Diff pairs renamed occurrence even when an extra occurrence is added',
    () {
      final calculator = ScheduleDiffCalculator();
      final oldEntry = ScheduleEntry(
        sourceIdentity: 'rapla:b6',
        room: 'E001',
        type: ScheduleEntryType.Exam,
        title: 'Klausur Netztechnik  KA-TINF25B6',
        professor: 'Prof. A',
        details: '',
        start: DateTime(2026, 12, 8, 9, 0),
        end: DateTime(2026, 12, 8, 11, 0),
      );
      final renamed = oldEntry.copyWith(title: 'Klausur Netztechnik');
      final extra = renamed.copyWith(
        start: DateTime(2026, 12, 10, 9, 0),
        end: DateTime(2026, 12, 10, 11, 0),
      );

      final diff = calculator.calculateDiff(
        Schedule.fromList([oldEntry]),
        Schedule.fromList([renamed, extra]),
        renamedTitles: {
          'rapla:b6|Klausur Netztechnik  KA-TINF25B6': 'Klausur Netztechnik',
        },
      );

      expect(diff.removedEntries, isEmpty);
      expect(diff.updatedEntries, hasLength(1));
      expect(diff.addedEntries, hasLength(1));
      expect(diff.addedEntries.single.start, extra.start);
    },
  );

  test(
    'Diff pairs closest renamed occurrence when another occurrence is canceled',
    () {
      final calculator = ScheduleDiffCalculator();
      final monday = ScheduleEntry(
        sourceIdentity: 'rapla:b6',
        room: 'E001',
        type: ScheduleEntryType.Class,
        title: 'Netztechnik B6',
        professor: '',
        details: '',
        start: DateTime(2026, 12, 7, 9, 0),
        end: DateTime(2026, 12, 7, 11, 0),
      );
      final wednesday = monday.copyWith(
        start: DateTime(2026, 12, 9, 9, 0),
        end: DateTime(2026, 12, 9, 11, 0),
      );
      final wednesdayRenamed = wednesday.copyWith(title: 'Netztechnik');

      final diff = calculator.calculateDiff(
        Schedule.fromList([monday, wednesday]),
        Schedule.fromList([wednesdayRenamed]),
        renamedTitles: {'rapla:b6|Netztechnik B6': 'Netztechnik'},
      );

      expect(diff.updatedEntries, hasLength(1));
      expect(diff.updatedEntries.single.entry.start, wednesday.start);
      expect(diff.removedEntries, hasLength(1));
      expect(diff.removedEntries.single.start, monday.start);
    },
  );
}

Schedule generateSchedule() {
  var scheduleEntries = <ScheduleEntry>[
    ScheduleEntry(
      room: "Room1",
      type: ScheduleEntryType.Class,
      title: "Chemistry",
      professor: "Mr. White",
      details: "We will make breaks",
      start: DateTime(2020, 06, 09, 10, 00),
      end: DateTime(2020, 06, 09, 12, 00),
    ),
    ScheduleEntry(
      room: "Room2",
      type: ScheduleEntryType.Class,
      title: "Computer Science",
      professor: "Mr. Turing",
      details: "Lorem",
      start: DateTime(2020, 06, 09, 13, 00),
      end: DateTime(2020, 06, 09, 14, 00),
    ),
    ScheduleEntry(
      room: "Room3",
      type: ScheduleEntryType.Class,
      title: "Physics",
      professor: "Mr. Hawking",
      details: "ipsum",
      start: DateTime(2020, 06, 09, 15, 00),
      end: DateTime(2020, 06, 09, 16, 00),
    ),
    ScheduleEntry(
      room: "Room3",
      type: ScheduleEntryType.Class,
      title: "Physics",
      professor: "Mr. Hawking",
      details: "ipsum",
      start: DateTime(2020, 06, 09, 17, 00),
      end: DateTime(2020, 06, 09, 18, 00),
    ),
  ];

  return Schedule.fromList(scheduleEntries);
}
