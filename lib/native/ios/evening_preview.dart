import 'dart:convert';
import 'dart:ui';

import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/notification_api.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/common/util/widget_navigation_payload.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/ui/notification/next_day_information_notification.dart';
import 'package:mutex/mutex.dart';

/// iOS cannot guarantee a background callback at 20:00. Queue a week of
/// local previews, replacing each weekday's slot whenever the cache changes.
class EveningPreview {
  final NotificationApi api;
  final PreferencesProvider preferences;
  final _mutex = Mutex();
  final DateTime Function() _now;
  EveningPreview(this.api, this.preferences, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  Future<void> sync(List<ScheduleEntry> visible) => _mutex.protect(() async {
    final enabled = await preferences.getNotifyAboutNextDay();
    final localization = L(
      Locale(
        (await preferences.getLastUsedLanguageCode() ?? 'en')
            .split(RegExp('[-_]'))
            .first,
      ),
    );
    final start = toTimeOfDayInFuture(_now(), 20, 0);
    for (var i = 0; i < NotificationApi.iosPreviewSlots; i++) {
      final at = addDays(start, i);
      // Above the random 30-bit notice ids, separate from negative class alarms.
      final id = NotificationApi.firstReservedNotificationId + at.weekday;
      final entry = NextDayInformationNotification.firstUpcoming(visible, at);
      if (!enabled || entry == null) {
        await api.cancelNotification(id);
      } else {
        await api.scheduleExactNotification(
          id: id,
          title: localization.notificationNextClassTitle,
          body: NextDayInformationNotification.messageFor(
            entry,
            at,
            localization,
          ),
          scheduledTime: at,
          payload: jsonEncode({
            widgetScheduleDayStart: entry.start.millisecondsSinceEpoch,
          }),
        );
      }
    }
  });
}
