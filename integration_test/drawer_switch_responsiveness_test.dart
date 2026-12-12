import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/date_management/ui/date_management_page.dart';
import 'package:dualmate/dualis/ui/dualis_page.dart';
import 'package:dualmate/main.dart' as app;
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('section switch opens the requested page immediately',
      (tester) async {
    SharedPreferences.setMockInitialValues(
      {
        PreferencesProvider.IsFirstStartKey: false,
        PreferencesProvider.ScheduleSourceType: ScheduleSourceType.None.index,
        PreferencesProvider.RaplaUrlKey: '',
        PreferencesProvider.UseDhMineForDates: false,
        PreferencesProvider.DontShowRateNowDialog: true,
        PreferencesProvider.DidShowWidgetHelpDialog: true,
      },
    );

    app.main();
    await tester.pumpAndSettle(const Duration(seconds: 2));
    await _dismissBlockingDialogs(tester);

    final dualisDestination =
        find.byKey(const ValueKey<String>('destination_dualis'));
    expect(dualisDestination, findsOneWidget);

    await tester.tap(dualisDestination, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(DualisPage), findsOneWidget);

    await tester.pumpAndSettle(const Duration(seconds: 2));
    await _dismissBlockingDialogs(tester);
    expect(find.byType(DualisPage), findsOneWidget);

    final datesDestination =
        find.byKey(const ValueKey<String>('destination_date_management'));
    expect(datesDestination, findsOneWidget);

    await tester.tap(datesDestination, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(DateManagementPage), findsOneWidget);

    await tester.pumpAndSettle(const Duration(seconds: 2));
    await _dismissBlockingDialogs(tester);
    expect(find.byType(DateManagementPage), findsOneWidget);
  });
}

Future<void> _dismissBlockingDialogs(WidgetTester tester) async {
  for (var attempt = 0; attempt < 5; attempt++) {
    final dialogs = find.byType(AlertDialog);
    if (dialogs.evaluate().isEmpty) {
      return;
    }

    final buttons = find.descendant(
      of: dialogs.first,
      matching: find.byType(TextButton),
    );

    if (buttons.evaluate().isEmpty) {
      await tester.pumpAndSettle(const Duration(milliseconds: 250));
      continue;
    }

    await tester.tap(buttons.first, warnIfMissed: false);
    await tester.pumpAndSettle(const Duration(milliseconds: 450));
  }
}
