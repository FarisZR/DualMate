import 'package:dualmate/common/appstart/app_initializer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    isForegroundHeavyInitialized = false;
  });

  test('foreground heavy init runs calendar-only path once', () async {
    var calendarCalls = 0;

    await initializeAppForegroundHeavy(
      runCalendarSync: () async {
        calendarCalls++;
      },
    );
    await initializeAppForegroundHeavy(
      runCalendarSync: () async {
        calendarCalls++;
      },
    );

    expect(calendarCalls, 1);
  });

  test('notification runtime permission is not auto-requested at startup', () {
    expect(shouldAutoRequestNotificationPermissionAtStartup(), isFalse);
  });
}
