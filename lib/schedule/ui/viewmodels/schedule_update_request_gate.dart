class ScheduleUpdateRequestGate {
  final Duration minInterval;
  DateTime? _lastRequestAt;
  DateTime? _lastStart;
  DateTime? _lastEnd;

  ScheduleUpdateRequestGate({
    this.minInterval = const Duration(milliseconds: 300),
  });

  bool shouldAllow(
    DateTime start,
    DateTime end,
    DateTime now, {
    bool force = false,
  }) {
    final lastRequestAt = _lastRequestAt;
    if (!force &&
        lastRequestAt != null &&
        _lastStart == start &&
        _lastEnd == end &&
        now.difference(lastRequestAt) < minInterval) {
      return false;
    }

    _lastRequestAt = now;
    _lastStart = start;
    _lastEnd = end;
    return true;
  }
}
