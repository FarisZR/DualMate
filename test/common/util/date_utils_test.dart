import 'package:dualmate/common/util/date_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (sunday, expectedMonday) in [
    (DateTime(2026, 3, 29, 12), DateTime(2026, 3, 23, 12)),
    (DateTime(2026, 10, 25, 12), DateTime(2026, 10, 19, 12)),
  ]) {
    test(
      'toDayOfWeek and addDays preserve wall-clock time across DST: $sunday',
      () {
        expect(toDayOfWeek(sunday, DateTime.monday), expectedMonday);
        expect(addDays(sunday, -6), expectedMonday);
      },
    );
  }

  test('calendar arithmetic preserves UTC and subsecond precision', () {
    final date = DateTime.utc(2026, 10, 24, 12, 30, 45, 123, 456);
    expect(addDays(date, 2), DateTime.utc(2026, 10, 26, 12, 30, 45, 123, 456));
    expect(
      toDayOfWeek(date, DateTime.monday),
      DateTime.utc(2026, 10, 19, 12, 30, 45, 123, 456),
    );
  });

  for (final (date, expectedMonday) in [
    (DateTime(2026, 3, 29, 23, 59), DateTime(2026, 3, 23)),
    (DateTime(2026, 10, 25, 2, 30), DateTime(2026, 10, 19)),
    (DateTime(2026, 3, 30, 0, 0), DateTime(2026, 3, 30)),
  ]) {
    test('week start is local Monday midnight across DST: $date', () {
      final monday = toStartOfWeek(date);
      expect(monday, expectedMonday);
      expect(monday.weekday, DateTime.monday);
      expect((monday.hour, monday.minute), (0, 0));
    });
  }

  test('calendar day key is zero padded and ignores the time', () {
    expect(calendarDayKey(DateTime(2026, 3, 5, 23, 59)), '2026-03-05');
    expect(calendarDayKey(DateTime(987, 12, 31)), '0987-12-31');
  });
}
