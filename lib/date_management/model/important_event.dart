import 'package:dualmate/schedule/model/schedule_entry.dart';

class ImportantEvent {
  final String title;
  final DateTime start;
  final DateTime end;
  final String professor;
  final String details;
  final String room;
  final ScheduleEntryType type;
  final String sourceIdentity;

  ImportantEvent({
    required this.title,
    required this.start,
    required this.end,
    this.professor = '',
    this.details = '',
    this.room = '',
    required this.type,
    this.sourceIdentity = '',
  });

  bool get isSingleDay => _isSameDay(start, end);

  bool get hasTime =>
      start.hour != 0 || start.minute != 0 || end.hour != 0 || end.minute != 0;

  bool _isSameDay(DateTime first, DateTime second) {
    return first.year == second.year &&
        first.month == second.month &&
        first.day == second.day;
  }

  ScheduleEntry toScheduleEntry() {
    return ScheduleEntry(
      start: start,
      end: end,
      title: title,
      details: details,
      professor: professor,
      room: room,
      type: type,
      sourceIdentity: sourceIdentity,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is ImportantEvent &&
        other.title == title &&
        other.start == start &&
        other.end == end &&
        other.professor == professor &&
        other.details == details &&
        other.room == room &&
        other.type == type &&
        other.sourceIdentity == sourceIdentity;
  }

  @override
  int get hashCode => Object.hash(
    title,
    start,
    end,
    professor,
    details,
    room,
    type,
    sourceIdentity,
  );
}
