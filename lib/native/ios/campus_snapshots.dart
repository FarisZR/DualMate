import 'package:dualmate/canteen/model/meal.dart';
import 'package:dualmate/date_management/ui/viewmodels/date_management_view_model.dart';
import 'package:dualmate/dualis/model/module.dart';
import 'package:dualmate/dualis/ui/viewmodels/study_grades_view_model.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_marker_event.dart';
import 'package:dualmate/schedule/reminders/class_reminder.dart';
import 'package:dualmate/schedule/ui/customization/timetable_customization_view_model.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/widgets/schedule_entry_alignment.dart';

typedef Snapshot = Map<String, Object?>;

// The keys identify occurrences across refreshes. Never send a configured URL,
// login, or password back to the presentation layer.
String occurrenceKey(ScheduleEntry entry) =>
    '${entry.sourceIdentity}/${entry.start.millisecondsSinceEpoch}/${entry.end.millisecondsSinceEpoch}/${entry.title}/${entry.room}';

Snapshot eventSnapshot(ScheduleEntry entry, [ClassReminderRule? rule]) => {
  'id': occurrenceKey(entry),
  'title': entry.title,
  'start': entry.start.millisecondsSinceEpoch,
  'end': entry.end.millisecondsSinceEpoch,
  'type': entry.type.name,
  'marker': ScheduleMarkerEvent.isMarkerEntry(entry),
  'room': entry.room,
  'professor': entry.professor,
  'details': entry.details,
  'minutes': rule?.offset.inMinutes,
  'recurring': rule?.scope == ClassReminderScope.recurring,
};

/// Both native calendars use the same overlap columns. All-day events belong
/// above the time grid so they don't narrow every other event on their day.
List<Snapshot> calendarEvents(
  List<ScheduleEntry> entries,
  ClassReminderRule? Function(ScheduleEntry) ruleFor,
) {
  final timed = entries.where((e) => !ScheduleMarkerEvent.isMarkerEntry(e));
  final columns = ScheduleEntryAlignmentAlgorithm().layoutEntries(
    timed.toList(),
  );
  final byEntry =
      Map<ScheduleEntry, ScheduleEntryAlignmentInformation>.identity()
        ..addEntries(columns.map((value) => MapEntry(value.entry, value)));
  return [
    for (final entry in entries)
      {
        ...eventSnapshot(entry, ruleFor(entry)),
        if (byEntry[entry] case ScheduleEntryAlignmentInformation column) ...{
          'left': column.leftColumn,
          'right': column.rightColumn,
        },
      },
  ];
}

Snapshot mealSnapshot(Meal meal) => {
  'date': meal.date.millisecondsSinceEpoch,
  'name': meal.name,
  'category': meal.category,
  'price': meal.price,
  'notes': meal.notes,
  'types': meal.mealTypes.map((type) => type.name).toList(),
};

Snapshot datesSnapshot(DateManagementViewModel dates) => {
  'loading': dates.isLoading || dates.isLoadingNextRaplaPage,
  'failed': dates.updateFailed || dates.nextRaplaPageFailed,
  'more':
      !dates.useDhMineForDates &&
      !dates.bothSourcesUnconfigured &&
      dates.hasMoreRaplaPages,
  'year': dates.currentSelectedYear,
  'years': dates.years,
  'database': dates.currentDateDatabase.id,
  'databases': [
    for (final db in dates.allDateDatabases)
      {'name': db.displayName, 'id': db.id},
  ],
  'past': dates.showPassedDates,
  'future': dates.showFutureDates,
  'events': [
    if (dates.useDhMineForDates)
      for (final entry in dates.allDates)
        eventSnapshot(
          ScheduleEntry(
            start: entry.start,
            end: entry.end,
            title: entry.description,
            details: entry.comment,
            professor: '',
            room: entry.room,
            type: ScheduleEntryType.SpecialEvent,
          ),
        )
    else
      for (final event in dates.visibleImportantEvents)
        eventSnapshot(event.toScheduleEntry()),
  ],
};

Snapshot gradesSnapshot(StudyGradesViewModel grades) => {
  'state': grades.loginState.name,
  'failed': grades.refreshFailed,
  'loading':
      grades.isLoadingAllModules ||
      grades.isLoadingStudyGrades ||
      grades.isLoadingSemesterNames ||
      grades.isLoadingCurrentSemester,
  if (grades.hasStudyGrades) ...{
    'gpa': grades.studyGrades.gpaTotal,
    'mainGpa': grades.studyGrades.gpaMainModules,
    'credits': grades.studyGrades.creditsGained,
    'total': grades.studyGrades.creditsTotal,
  },
  'semesters': grades.allSemesterNames,
  'semester': grades.currentSemesterName,
  'modules': grades.currentSemester.modules.map(_module).toList(),
  'all': grades.allModules.map(_module).toList(),
};

Snapshot _module(Module module) => {
  'id': module.id,
  'name': module.name,
  'grade': module.grade,
  'credits': module.credits,
  'state': module.state.name,
  'exams': [
    for (final exam in module.exams)
      {
        'name': exam.name,
        'semester': exam.semester,
        'grade': exam.grade.gradeValue,
        'state': exam.grade.state.name,
      },
  ],
};

Snapshot editorSnapshot(TimetableCustomizationViewModel editor) => {
  'sources': [
    for (final source in editor.sources)
      {
        'id': source.id,
        'name': source.label,
        'type': source.type.name,
        'modules': [
          for (final title in editor.modules[source.id] ?? const <String>[])
            {'title': title, 'selected': source.includes(title)},
        ],
      },
  ],
  'dirty': editor.dirty,
};

/// Only include fields rendered on the home screen. The extension never needs
/// access to accounts, the timetable configuration or the full database.
Snapshot widgetSnapshot(
  List<ScheduleEntry> entries,
  Iterable<Meal> meals, {
  required DateTime start,
  required DateTime end,
}) => {
  'start': start.millisecondsSinceEpoch,
  'end': end.millisecondsSinceEpoch,
  'events': [
    for (final (index, e) in entries.indexed)
      {
        'id': index,
        'start': e.start.millisecondsSinceEpoch,
        'title': e.title,
        'room': e.room,
        'marker': ScheduleMarkerEvent.isMarkerEntry(e),
      },
  ],
  'meals': [
    for (final (index, m) in meals.indexed)
      {
        'id': index,
        'date': m.date.millisecondsSinceEpoch,
        'name': m.name,
        'price': m.price,
      },
  ],
};
