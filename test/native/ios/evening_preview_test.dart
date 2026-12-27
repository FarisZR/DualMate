import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/ui/notification_api.dart';
import 'package:dualmate/native/ios/evening_preview.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:flutter_test/flutter_test.dart';

class _Preferences implements PreferencesProvider {
  bool enabled = true;

  @override
  Future<bool> getNotifyAboutNextDay() async => enabled;

  @override
  Future<String?> getLastUsedLanguageCode() async => 'de-DE';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Alerts extends VoidNotificationApi {
  final pending = <int, (DateTime, String)>{};
  final cancelled = <int>{};
  @override
  Future<void> scheduleExactNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledTime,
    required String payload,
  }) async {
    pending[id] = (scheduledTime, body);
  }

  @override
  Future<void> cancelNotification(int id) async {
    pending.remove(id);
    cancelled.add(id);
  }
}

void main() {
  test(
    'evening alerts are replaced across DST and withdrawn on opt-out',
    () async {
      final api = _Alerts();
      final preferences = _Preferences();
      final preview = EveningPreview(
        api,
        preferences,
        now: () => DateTime(2026, 3, 27, 21),
      );
      ScheduleEntry course(int day) => ScheduleEntry(
        title: 'Recht',
        start: DateTime(2026, 3, day, 9),
        end: DateTime(2026, 3, day, 11),
        type: ScheduleEntryType.Class,
        professor: '',
        room: '',
        details: '',
      );
      await preview.sync([course(28), course(29), course(30)]);
      expect(api.pending.values.map((e) => e.$1), [
        DateTime(2026, 3, 28, 20),
        DateTime(2026, 3, 29, 20),
      ]);
      expect(api.pending.values.last.$2.toLowerCase(), contains('morgen'));
      expect(api.cancelled, hasLength(5));
      await preview.sync([course(30)]);
      expect(api.pending.values.single.$1, DateTime(2026, 3, 29, 20));
      preferences.enabled = false;
      await preview.sync([course(30)]);
      expect(api.pending, isEmpty);
      expect(api.cancelled, hasLength(7));
    },
  );
}
