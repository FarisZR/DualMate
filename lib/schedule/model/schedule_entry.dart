enum ScheduleEntryType {
  Unknown,
  Class,
  Online,
  PublicHoliday,
  Exam,
  SpecialEvent,
}

class ScheduleEntry {
  int? id;
  final DateTime start;
  final DateTime end;
  final String title;
  final String details;
  final String professor;
  final String room;
  final ScheduleEntryType type;
  final String sourceIdentity;
  final String? externalId;

  ScheduleEntry({
    this.id,
    required this.start,
    required this.end,
    required this.title,
    required this.details,
    required this.professor,
    required this.room,
    required this.type,
    this.sourceIdentity = '',
    this.externalId,
  });

  Record get keyWithoutId =>
      (sourceIdentity, start, end, title, details, professor, room, type);

  List<String> getDifferentProperties(ScheduleEntry entry) {
    var changedProperties = <String>[];

    if (title != entry.title) {
      changedProperties.add("title");
    }
    if (start != entry.start) {
      changedProperties.add("start");
    }
    if (end != entry.end) {
      changedProperties.add("end");
    }
    if (details != entry.details) {
      changedProperties.add("details");
    }
    if (professor != entry.professor) {
      changedProperties.add("professor");
    }
    if (room != entry.room) {
      changedProperties.add("room");
    }
    if (type != entry.type) {
      changedProperties.add("type");
    }

    return changedProperties;
  }

  ScheduleEntry copyWith({
    String? sourceIdentity,
    DateTime? start,
    DateTime? end,
    String? title,
    String? details,
    String? professor,
    String? room,
    ScheduleEntryType? type,
    String? externalId,
  }) {
    return ScheduleEntry(
      id: id,
      sourceIdentity: sourceIdentity ?? this.sourceIdentity,
      start: start ?? this.start,
      end: end ?? this.end,
      title: title ?? this.title,
      details: details ?? this.details,
      professor: professor ?? this.professor,
      room: room ?? this.room,
      type: type ?? this.type,
      externalId: externalId ?? this.externalId,
    );
  }
}
