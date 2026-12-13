import 'package:dualmate/common/ui/colors.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:flutter/material.dart';

typedef ColorDelegate = Color Function(BuildContext context);

final Map<ScheduleEntryType, ColorDelegate> scheduleEntryTypeColorMapping = {
  ScheduleEntryType.PublicHoliday: colorScheduleEntryPublicHoliday,
  ScheduleEntryType.Class: colorScheduleEntryClass,
  ScheduleEntryType.Exam: colorScheduleEntryExam,
  ScheduleEntryType.Online: colorScheduleEntryOnline,
  ScheduleEntryType.SpecialEvent: colorScheduleEntrySpecialEvent,
  ScheduleEntryType.Unknown: colorScheduleEntryUnknown,
};

Color scheduleEntryTypeToColor(
  BuildContext context,
  ScheduleEntryType type,
) {
  return scheduleEntryTypeColorMapping[type]!(context);
}
