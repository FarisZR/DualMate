enum ScheduleSourceType { None, Rapla, Dualis, Ical }

extension ScheduleSourceTypeTelemetry on ScheduleSourceType {
  /// Source label sent with performance telemetry; never identifies a course.
  String get telemetryName => switch (this) {
    ScheduleSourceType.Rapla => 'rapla',
    ScheduleSourceType.Ical => 'ical',
    ScheduleSourceType.Dualis || ScheduleSourceType.None => 'unknown',
  };
}
