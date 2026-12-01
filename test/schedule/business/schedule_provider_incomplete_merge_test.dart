import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ScheduleEntry entry(String source, String title, int hour) => ScheduleEntry(
    start: DateTime(2026, 12, 7, hour),
    end: DateTime(2026, 12, 7, hour + 1),
    title: title,
    details: '',
    professor: '',
    room: '',
    type: ScheduleEntryType.Class,
    sourceIdentity: source,
  );

  test('healthy sources show fresh entries, failed ones keep the cache', () {
    final merged = ScheduleProvider.mergeIncompleteSchedule(
      fresh: Schedule.fromList([entry('main', 'Main fresh', 9)]),
      cached: Schedule.fromList([
        entry('main', 'Main stale', 8),
        entry('extra', 'Extra cached', 11),
      ]),
      failedSourceIdentities: {'extra'},
    );

    expect(merged.entries.map((e) => e.title), ['Main fresh', 'Extra cached']);
  });

  test('a failed source with no cache keeps its partial fresh entries', () {
    final merged = ScheduleProvider.mergeIncompleteSchedule(
      fresh: Schedule.fromList([
        entry('main', 'Main partial', 9),
        entry('extra', 'Extra fresh', 12),
      ]),
      cached: Schedule.fromList([entry('extra', 'Extra cached', 11)]),
      failedSourceIdentities: {'main'},
    );

    expect(merged.entries.map((e) => e.title), ['Main partial', 'Extra fresh']);
  });

  test('an unattributed failure prefers the non-empty cache', () {
    final merged = ScheduleProvider.mergeIncompleteSchedule(
      fresh: Schedule.fromList([entry('main', 'Fresh', 9)]),
      cached: Schedule.fromList([entry('main', 'Cached', 8)]),
      failedSourceIdentities: null,
    );

    expect(merged.entries.single.title, 'Cached');
  });
}
