import 'package:dualmate/common/data/database_entity.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';

class ScheduleEntryEntity extends DatabaseEntity {
  late ScheduleEntry _scheduleEntry;

  ScheduleEntryEntity.fromModel(ScheduleEntry scheduleEntry) {
    _scheduleEntry = scheduleEntry;
  }

  ScheduleEntryEntity.fromMap(Map<String, dynamic> map) {
    fromMap(map);
  }

  @override
  void fromMap(Map<String, dynamic> map) {
    DateTime startDate = DateTime.fromMillisecondsSinceEpoch(map["start"] ?? 0);

    DateTime endDate = DateTime.fromMillisecondsSinceEpoch(map["end"] ?? 0);

    _scheduleEntry = ScheduleEntry(
      id: map["id"],
      sourceIdentity: map['sourceIdentity'] ?? '',
      start: startDate,
      end: endDate,
      details: map["details"] ?? "",
      professor: map["professor"] ?? "",
      title: map["title"] ?? "",
      room: map["room"] ?? "",
      type: ScheduleEntryType.values[map["type"]],
      externalId: map['externalId'] as String?,
    );
  }

  @override
  Map<String, dynamic> toMap() {
    return {
      "id": _scheduleEntry.id,
      "sourceIdentity": _scheduleEntry.sourceIdentity,
      "start": _scheduleEntry.start.millisecondsSinceEpoch,
      "end": _scheduleEntry.end.millisecondsSinceEpoch,
      "details": _scheduleEntry.details,
      "professor": _scheduleEntry.professor,
      "room": _scheduleEntry.room,
      "title": _scheduleEntry.title,
      "type": _scheduleEntry.type.index,
      "externalId": _scheduleEntry.externalId,
    };
  }

  ScheduleEntry asScheduleEntry() => _scheduleEntry;

  static const overlappingWindow = 'end>? AND start<?';

  static const matchingOccurrence =
      'start=? AND end=? AND title=? AND details=? AND professor=? AND sourceIdentity=?';

  static List<Object> occurrenceBindings(ScheduleEntry entry) => [
    entry.start.millisecondsSinceEpoch,
    entry.end.millisecondsSinceEpoch,
    entry.title,
    entry.details,
    entry.professor,
    entry.sourceIdentity,
  ];

  static ScheduleEntry decode(Map<String, Object?> row) =>
      ScheduleEntryEntity.fromMap(row).asScheduleEntry();

  static String tableName() => "ScheduleEntries";
}
