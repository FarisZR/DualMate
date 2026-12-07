import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/timetable_configuration.dart';
import 'package:dualmate/schedule/data/timetable_repository.dart';

class ScheduleFilter {
  final TimetableRepository _timetables;

  ScheduleFilter(this._timetables);

  Future<Schedule> filter(Schedule original) async {
    final configurations = await _timetables.load();
    return filterWithConfigurations(original, configurations);
  }

  Schedule filterWithConfigurations(
    Schedule original,
    List<TimetableConfiguration> configurations,
  ) {
    final byId = {for (final source in configurations) source.id: source};
    return original.copyWith(
      entries: original.entries.where((entry) {
        final source =
            byId[entry.sourceIdentity] ??
            (entry.sourceIdentity.isEmpty && configurations.isNotEmpty
                ? configurations.first
                : null);
        return source != null && source.includes(entry.title);
      }).toList(),
    );
  }
}
