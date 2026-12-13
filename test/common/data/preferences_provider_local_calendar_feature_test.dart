import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/features/local_calendar_feature.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/in_memory_storage.dart';

void main() {
  late InMemoryPreferencesAccess preferencesAccess;
  late PreferencesProvider provider;

  setUp(() {
    preferencesAccess = InMemoryPreferencesAccess({
      'isCalendarSyncEnabled': true,
      'SelectedCalendarId': 'calendar-1',
    });
    provider = PreferencesProvider(
      preferencesAccess,
      InMemorySecureStorageAccess(),
    );
  });

  test(
    'calendar sync preference follows the local calendar build flag',
    () async {
      expect(
        await provider.isCalendarSyncEnabled(),
        isLocalCalendarFeatureEnabled,
      );

      await provider.setIsCalendarSyncEnabled(true);
      expect(
        preferencesAccess.values['isCalendarSyncEnabled'],
        isLocalCalendarFeatureEnabled,
      );

      await provider.setIsCalendarSyncEnabled(false);
      expect(await provider.isCalendarSyncEnabled(), isFalse);
      expect(preferencesAccess.values['isCalendarSyncEnabled'], isFalse);
    },
  );

  test(
    'clearing the selected calendar stores an empty id in every build',
    () async {
      await provider.setSelectedCalendar(null);

      expect(preferencesAccess.values['SelectedCalendarId'], '');
      if (!isLocalCalendarFeatureEnabled) {
        // The enabled build resolves the id against native calendars instead.
        expect(await provider.getSelectedCalendar(), isNull);
      }
    },
  );
}
