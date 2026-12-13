DateTime toStartOfDay(DateTime dateTime) {
  return DateTime(dateTime.year, dateTime.month, dateTime.day, 0, 0, 0);
}

DateTime toStartOfMonth(DateTime dateTime) {
  return DateTime(dateTime.year, dateTime.month, 1, 0, 0, 0);
}

DateTime tomorrow(DateTime dateTime) {
  return addDays(dateTime, 1);
}

DateTime addDays(DateTime dateTime, int days) {
  return dateTime.copyWith(day: dateTime.day + days);
}

/// Local midnight of the Monday that starts the week containing [dateTime].
DateTime toStartOfWeek(DateTime dateTime) {
  return DateTime(
    dateTime.year,
    dateTime.month,
    dateTime.day - (dateTime.weekday - DateTime.monday),
  );
}

/// `yyyy-MM-dd` of the calendar day, independent of the time of day.
String calendarDayKey(DateTime dateTime) {
  return '${dateTime.year.toString().padLeft(4, '0')}-'
      '${dateTime.month.toString().padLeft(2, '0')}-'
      '${dateTime.day.toString().padLeft(2, '0')}';
}

DateTime toPreviousWeek(DateTime dateTime) {
  return DateTime(
    dateTime.year,
    dateTime.month,
    dateTime.day - 7,
    dateTime.hour,
    dateTime.minute,
    dateTime.second,
  );
}

DateTime toNextWeek(DateTime dateTime) {
  return DateTime(
    dateTime.year,
    dateTime.month,
    dateTime.day + 7,
    dateTime.hour,
    dateTime.minute,
    dateTime.second,
  );
}

DateTime toNextMonth(DateTime dateTime) {
  return DateTime(
    dateTime.year,
    dateTime.month + 1,
    dateTime.day,
    dateTime.hour,
    dateTime.minute,
    dateTime.second,
  );
}

DateTime toTimeOfDayInFuture(DateTime dateTime, int hour, int minute) {
  var newDateTime = DateTime(
    dateTime.year,
    dateTime.month,
    dateTime.day,
    hour,
    minute,
  );

  if (dateTime.isAfter(newDateTime)) newDateTime = tomorrow(newDateTime);

  return newDateTime;
}

bool isAtSameDay(DateTime date1, DateTime date2) {
  return date1.year == date2.year &&
      date1.month == date2.month &&
      date1.day == date2.day;
}

DateTime toDayOfWeek(DateTime dateTime, int weekday) {
  var startOfWeek = addDays(dateTime, -dateTime.weekday);
  return addDays(startOfWeek, weekday);
}

bool isAtMidnight(DateTime dateTime) {
  return dateTime.hour == 0 && dateTime.minute == 0;
}
