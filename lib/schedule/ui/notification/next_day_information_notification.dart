import 'dart:ui';

import 'package:dualmate/common/background/task_callback.dart';
import 'package:dualmate/common/background/work_scheduler_service.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/notification_api.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/common/util/string_utils.dart';
import 'package:dualmate/schedule/data/schedule_entry_repository.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_marker_event.dart';
import 'package:intl/intl.dart';
import 'package:dualmate/schedule/business/schedule_filter.dart';

class NextDayInformationNotification extends TaskCallback {
  final PreferencesProvider _preferencesProvider;
  final NotificationApi _notificationApi;
  final ScheduleEntryRepository _scheduleEntryRepository;
  final WorkSchedulerService _scheduler;
  final DateTime Function() _now;
  final ScheduleFilter _scheduleFilter;

  NextDayInformationNotification(
    this._notificationApi,
    this._scheduleEntryRepository,
    this._scheduler,
    this._preferencesProvider,
    this._scheduleFilter, {
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  @override
  Future<void> run() async {
    await schedule();

    if (!await _preferencesProvider.getNotifyAboutNextDay()) {
      return;
    }

    final now = _now();
    final cached = await _scheduleEntryRepository.queryScheduleBetweenDates(
      now,
      addDays(toStartOfDay(now), 2),
    );
    final visible = await _scheduleFilter.filter(cached);
    final next = firstUpcoming(visible.entries, now);
    if (next == null) return;
    final localization = await _loadLocalization();
    await _notificationApi.showNotification(
      localization.notificationNextClassTitle,
      messageFor(next, now, localization),
    );
  }

  static ScheduleEntry? firstUpcoming(
    Iterable<ScheduleEntry> entries,
    DateTime at,
  ) {
    final end = addDays(toStartOfDay(at), 2);
    ScheduleEntry? next;
    for (final entry in entries) {
      if (!entry.start.isAfter(at) ||
          !entry.start.isBefore(end) ||
          ScheduleMarkerEvent.isMarkerEntry(entry))
        continue;
      if (next == null || entry.start.isBefore(next.start)) next = entry;
    }
    return next;
  }

  static String messageFor(ScheduleEntry next, DateTime at, L localization) {
    final template = isAtSameDay(next.start, at)
        ? localization.notificationNextClassNextClassAtMessage
        : localization.notificationNextClassTomorrow;
    return interpolate(template, [
      next.title,
      DateFormat.Hm().format(next.start),
    ]);
  }

  Future<L> _loadLocalization() async {
    final languageCode = await _preferencesProvider.getLastUsedLanguageCode();
    return L(Locale(languageCode ?? 'en'));
  }

  @override
  Future<void> schedule() async {
    var nextSchedule = toTimeOfDayInFuture(_now(), 20, 00);
    await _scheduler.scheduleOneShotTaskAt(
      nextSchedule,
      "NextDayInformationNotification" + DateFormat.yMd().format(nextSchedule),
      "NextDayInformationNotification",
    );
  }

  @override
  Future<void> cancel() async {
    var nextSchedule = toTimeOfDayInFuture(_now(), 20, 00);
    await _scheduler.cancelTask(
      "NextDayInformationNotification" + DateFormat.yMd().format(nextSchedule),
    );
  }

  @override
  String getName() {
    return name;
  }

  static String get name => "NextDayInformationNotification";
}
