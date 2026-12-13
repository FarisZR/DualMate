import 'package:dualmate/schedule/model/schedule_entry.dart';

class Schedule {
  final List<ScheduleEntry> entries;
  final List<String> urls = [];

  Schedule() : entries = <ScheduleEntry>[];

  Schedule.fromList(this.entries);

  void addEntry(ScheduleEntry entry) {
    entries.add(entry);
  }

  void merge(Schedule schedule) {
    // TODO: Return new schedule instead of adding it to the list
    urls.addAll(schedule.urls);

    final seen = entries.map((entry) => entry.keyWithoutId).toSet();
    for (final newEntry in schedule.entries) {
      if (seen.add(newEntry.keyWithoutId)) entries.add(newEntry);
    }
  }

  Schedule trim(DateTime startDate, DateTime endDate) {
    var newList = <ScheduleEntry>[];

    for (var entry in entries) {
      if (startDate.isBefore(entry.end) && endDate.isAfter(entry.start)) {
        newList.add(entry);
      }
    }

    var schedule = Schedule.fromList(newList);
    schedule.urls.addAll(urls);

    return schedule;
  }

  Schedule copyWith({List<ScheduleEntry>? entries}) {
    var schedule = Schedule.fromList(entries ?? this.entries);

    schedule.urls.addAll(urls);

    return schedule;
  }
}
