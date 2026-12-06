import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/viewmodels/base_view_model.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/widgets/schedule_widget.dart';
import 'package:dualmate/ui/main_page.dart';
import 'package:dualmate/ui/navigation/navigation_entry.dart';
import 'package:dualmate/ui/navigation_drawer.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildApp(Widget home) => MaterialApp(
    localizationsDelegates: const [
      LocalizationDelegate(),
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      DefaultCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('en'), Locale('de')],
    home: home,
  );

  testWidgets(
    'MainPage switches between tablet and phone layout when resized across 600dp',
    (tester) async {
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(852, 883);

      await tester.pumpWidget(
        buildApp(
          MainPage(
            showAppLaunchDialogs: false,
            entries: [_StubNavigationEntry()],
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();
      await tester.pump();

      // Unfolded foldable / tablet: permanent side drawer is shown.
      expect(find.byType(MyNavigationDrawer), findsOneWidget);
      expect(
        tester
            .widget<MyNavigationDrawer>(find.byType(MyNavigationDrawer))
            .isInDrawer,
        isFalse,
      );

      // Folded cover screen (443x994): switches to phone layout without permanent sidebar.
      tester.view.physicalSize = const Size(443, 994);
      await tester.pump();

      expect(find.byType(MyNavigationDrawer), findsNothing);
      expect(find.byTooltip('Open navigation menu'), findsOneWidget);

      // Unfolding again restores the permanent side drawer.
      tester.view.physicalSize = const Size(852, 883);
      await tester.pump();

      expect(find.byType(MyNavigationDrawer), findsOneWidget);
      expect(
        tester
            .widget<MyNavigationDrawer>(find.byType(MyNavigationDrawer))
            .isInDrawer,
        isFalse,
      );

      // Flush InteractionIdleCoordinator's quiet-period timer before teardown.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 200));
    },
  );

  testWidgets('ScheduleWidget day headers do not overflow in narrow windows', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildApp(
        Scaffold(
          body: SizedBox(
            width: 190,
            height: 600,
            child: ScheduleWidget(
              schedule: Schedule.fromList([
                ScheduleEntry(
                  start: DateTime(2026, 11, 30, 9),
                  end: DateTime(2026, 11, 30, 11),
                  title: 'Theoretische Informatik',
                  room: 'E001',
                  type: ScheduleEntryType.Class,
                  details: '',
                  professor: '',
                ),
              ]),
              displayStart: DateTime(2026, 11, 30),
              displayEnd: DateTime(2026, 12, 4),
              onScheduleEntryTap: (_) {},
              now: DateTime(2026, 11, 30, 10),
              displayStartHour: 7,
              displayEndHour: 19,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
  });
}

class _StubViewModel extends BaseViewModel {}

class _StubNavigationEntry extends NavigationEntry<_StubViewModel> {
  @override
  String get route => 'schedule';

  @override
  String title(BuildContext context) => 'Schedule';

  @override
  Widget icon(BuildContext context) => const Icon(Icons.calendar_today);

  @override
  _StubViewModel initViewModel() => _StubViewModel();

  @override
  Widget build(BuildContext context) => const Text('Body');
}
