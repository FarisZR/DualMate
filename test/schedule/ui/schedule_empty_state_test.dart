import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/schedule/ui/widgets/schedule_empty_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) => MaterialApp(
  localizationsDelegates: const [
    LocalizationDelegate(),
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  supportedLocales: const [Locale('en'), Locale('de')],
  home: Scaffold(body: child),
);

void main() {
  testWidgets('an unusable saved link asks to check it, not to set one up', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(const ScheduleEmptyState(unusableTimetable: true)),
    );

    expect(find.textContaining("link can't be opened"), findsOneWidget);
    expect(find.text('Check link'), findsOneWidget);
    expect(
      find.textContaining('Add a timetable to see your classes here.'),
      findsNothing,
    );
  });

  testWidgets('no timetable keeps the setup prompt', (tester) async {
    await tester.pumpWidget(_app(const ScheduleEmptyState()));

    expect(
      find.textContaining('Add a timetable to see your classes here.'),
      findsOneWidget,
    );
    expect(find.text('Configure'), findsOneWidget);
  });
}
