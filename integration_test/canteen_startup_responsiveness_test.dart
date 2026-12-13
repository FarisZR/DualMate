import 'package:dualmate/canteen/ui/canteen_page.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/blocking_dialogs.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('cold startup allows immediate canteen interactions',
      (tester) async {
    SharedPreferences.setMockInitialValues(
      {
        PreferencesProvider.IsFirstStartKey: false,
        PreferencesProvider.ScheduleSourceType: ScheduleSourceType.Rapla.index,
        PreferencesProvider.RaplaUrlKey: '',
        PreferencesProvider.DontShowRateNowDialog: true,
        PreferencesProvider.DidShowWidgetHelpDialog: true,
      },
    );

    app.main();
    await tester.pumpAndSettle(const Duration(seconds: 2));
    await dismissBlockingDialogs(tester);

    final canteenDestination = find.byKey(
      const ValueKey<String>('destination_canteen'),
    );
    expect(canteenDestination, findsOneWidget);
    await tester.tap(canteenDestination, warnIfMissed: false);
    await tester.pumpAndSettle(const Duration(seconds: 2));
    await dismissBlockingDialogs(tester);

    expect(find.byType(CanteenPage), findsOneWidget);

    final pageViewFinder = find.byType(PageView);
    if (pageViewFinder.evaluate().isNotEmpty) {
      await tester.fling(pageViewFinder.first, const Offset(-320, 0), 1400);
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      await tester.fling(pageViewFinder.first, const Offset(320, 0), 1400);
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      await tester.fling(pageViewFinder.first, const Offset(-320, 0), 1400);
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
    }

    expect(find.byType(CanteenPage), findsOneWidget);
  });
}
