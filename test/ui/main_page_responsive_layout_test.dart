import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/viewmodels/base_view_model.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/widgets/schedule_widget.dart';
import 'package:dualmate/ui/main_page.dart';
import 'package:dualmate/ui/navigation/navigation_entry.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    routes: {'settings': (_) => const Scaffold(body: Text('Settings route'))},
    home: home,
  );

  testWidgets(
    'resizing keeps the active section and changes navigation at 600dp',
    (tester) async {
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 720);
      await tester.pumpWidget(
        buildApp(
          MainPage(
            showAppLaunchDialogs: false,
            entries: [
              for (final name in [
                'schedule',
                'canteen',
                'dualis',
                'date_management',
              ])
                _StubNavigationEntry(name),
            ],
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationDestination), findsNWidgets(4));
      expect(find.byType(Drawer), findsNothing);
      await tester.tap(find.byKey(const ValueKey('destination_dualis')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
      for (final width in [600.0, 852.0, 443.0]) {
        tester.view.physicalSize = Size(width, 883);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('main_section_dualis')),
          findsOneWidget,
        );
        if (width >= 600) {
          expect(find.byType(NavigationBar), findsNothing);
          expect(
            tester
                .widget<NavigationRail>(find.byType(NavigationRail))
                .selectedIndex,
            2,
          );
        } else {
          expect(find.byType(NavigationRail), findsNothing);
          expect(
            tester
                .widget<NavigationBar>(find.byType(NavigationBar))
                .selectedIndex,
            2,
          );
        }
        await tester.tap(find.byTooltip('Settings'));
        await tester.pumpAndSettle();
        expect(find.text('Settings route'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('main_section_dualis')),
          findsOneWidget,
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 200));
    },
  );

  testWidgets('tablet rail stays pinned and triggers selection haptics', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    final haptics = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call.arguments as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(
      buildApp(
        MainPage(
          showAppLaunchDialogs: false,
          entries: [
            _StubNavigationEntry('schedule', ownBar: true),
            _StubNavigationEntry('dualis'),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();

    for (final size in const [Size(800, 1280), Size(1280, 800)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('destination_schedule')));
      await tester.pumpAndSettle();
      final railSchedule = tester.getRect(find.byType(NavigationRail));
      expect(railSchedule.top, 0);
      await tester.tap(find.byKey(const ValueKey('destination_dualis')));
      await tester.pumpAndSettle();
      final railDualis = tester.getRect(find.byType(NavigationRail));
      expect(railDualis.top, 0);
      expect(
        tester.getRect(find.byType(AppBar)).left,
        greaterThanOrEqualTo(railDualis.right),
      );
    }
    expect(haptics, contains('HapticFeedbackType.selectionClick'));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 200));
  });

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
  final String route;
  final bool ownBar;
  _StubNavigationEntry(this.route, {this.ownBar = false});

  @override
  bool get ownsAppBar => ownBar;

  @override
  String title(BuildContext context) =>
      route == 'date_management' ? 'Dates' : route;

  @override
  Widget icon(BuildContext context) => const Icon(Icons.calendar_today);

  @override
  _StubViewModel initViewModel() => _StubViewModel();

  @override
  Widget build(BuildContext context) => ownBar
      ? Column(
          children: [
            AppBar(automaticallyImplyLeading: false, title: Text(route)),
            const Expanded(child: Text('Body')),
          ],
        )
      : const Text('Body');
}
