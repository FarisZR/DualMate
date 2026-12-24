import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/widgets/schedule_current_time_indicator.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/widgets/schedule_render_data.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/widgets/schedule_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final animated in [false, true]) {
    for (final brightness in Brightness.values) {
      testWidgets('elapsed class time dims ($brightness, animated=$animated)', (
        tester,
      ) async {
        final viewport = animated
            ? ValueNotifier(const ScheduleViewport(startHour: 7, endHour: 19))
            : null;
        if (viewport != null) addTearDown(viewport.dispose);
        final end = DateTime(2026, 2, 11, 12);
        const hour = Duration(hours: 1);
        final schedule = Schedule.fromList([
          _entry(end.subtract(hour), end, 'Morning'),
          _entry(end, end.add(hour), 'Noon'),
          _entry(end.add(hour), end.add(hour * 2), 'Later'),
        ]);
        ScheduleEntry? tapped;
        Future<void> show(DateTime now) => tester.pumpWidget(
          _buildApp(
            now: now,
            schedule: schedule,
            brightness: brightness,
            viewport: viewport,
            onTap: (entry) => tapped = entry,
          ),
        );
        BoxDecoration decoration(String title) {
          final ink = tester.widget<Ink>(
            find.ancestor(of: find.text(title), matching: find.byType(Ink)),
          );
          return ink.decoration! as BoxDecoration;
        }

        Color fill(String title) => decoration(title).color!;

        await show(end.subtract(hour));
        final normal = fill('Morning');
        await show(end.subtract(const Duration(minutes: 45)));
        final split = decoration('Morning').gradient! as LinearGradient;
        expect(split.begin, Alignment.topCenter);
        expect(split.end, Alignment.bottomCenter);
        expect(split.colors.last, normal);
        final card = tester.getRect(
          find.ancestor(of: find.text('Morning'), matching: find.byType(Ink)),
        );
        final line = tester.getCenter(
          find.byKey(ScheduleCurrentTimeIndicator.lineKey),
        );
        for (final stop in split.stops!) {
          expect(card.top + stop * card.height, closeTo(line.dy, 0.01));
        }
        await show(end);
        expect(fill('Morning'), split.colors.first);
        expect(
          fill('Morning').computeLuminance(),
          lessThan(normal.computeLuminance()),
        );
        expect(fill('Noon'), normal);
        expect(fill('Later'), normal);
        await tester.tap(find.text('Morning'));
        expect(tapped?.title, 'Morning');

        await show(end.add(const Duration(days: 7)));
        expect(fill('Later'), fill('Morning'));
        expect(fill('Later'), isNot(normal));
      });
    }
  }

  testWidgets('shows weekly current-time indicator when now is in range', (
    tester,
  ) async {
    await tester.pumpWidget(_buildApp(now: DateTime(2026, 2, 11, 12, 15)));

    expect(find.byType(ScheduleCurrentTimeIndicator), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets('the current-time line is plain and neutral in $brightness', (
      tester,
    ) async {
      final now = DateTime(2026, 2, 11, 12, 15);
      await tester.pumpWidget(_buildApp(now: now, brightness: brightness));
      final line = find.byKey(ScheduleCurrentTimeIndicator.lineKey);
      final marker = find.byKey(ScheduleCurrentTimeIndicator.markerKey);
      final onSurface = Theme.of(tester.element(line)).colorScheme.onSurface;
      final painted = find.descendant(
        of: find.byType(ScheduleCurrentTimeIndicator),
        matching: find.byType(DecoratedBox),
      );
      expect(painted, findsNWidgets(2));
      for (final box in tester.widgetList<DecoratedBox>(painted)) {
        expect((box.decoration as BoxDecoration).color, onSurface);
      }
      // The dot sits on the edge of the day, where the line starts.
      expect(tester.getCenter(marker), tester.getRect(line).centerLeft);
    });
  }

  testWidgets('the dot is not cut off on the first day', (tester) async {
    await tester.pumpWidget(_buildApp(now: DateTime(2026, 2, 9, 12, 15)));
    final marker = find.byKey(ScheduleCurrentTimeIndicator.markerKey);
    final line = find.byKey(ScheduleCurrentTimeIndicator.lineKey);
    expect(tester.getRect(marker).left, tester.getRect(line).left);
  });

  testWidgets('hides weekly current-time indicator before visible hours', (
    tester,
  ) async {
    await tester.pumpWidget(_buildApp(now: DateTime(2026, 2, 11, 6, 55)));

    expect(find.byType(ScheduleCurrentTimeIndicator), findsNothing);
  });

  testWidgets('shows weekly current-time indicator at visible start hour', (
    tester,
  ) async {
    await tester.pumpWidget(_buildApp(now: DateTime(2026, 2, 11, 7, 0)));

    expect(find.byType(ScheduleCurrentTimeIndicator), findsOneWidget);
  });

  testWidgets('hides weekly current-time indicator after visible hours', (
    tester,
  ) async {
    await tester.pumpWidget(_buildApp(now: DateTime(2026, 2, 11, 19, 0)));

    expect(find.byType(ScheduleCurrentTimeIndicator), findsNothing);
  });

  testWidgets('hides weekly current-time indicator when today is not visible', (
    tester,
  ) async {
    await tester.pumpWidget(_buildApp(now: DateTime(2026, 3, 1, 12, 0)));

    expect(find.byType(ScheduleCurrentTimeIndicator), findsNothing);
  });

  testWidgets('weekly current-time indicator does not block entry taps', (
    tester,
  ) async {
    var tapCount = 0;

    await tester.pumpWidget(
      _buildApp(
        now: DateTime(2026, 2, 11, 12, 15),
        schedule: Schedule.fromList([
          _entry(
            DateTime(2026, 2, 11, 12, 0),
            DateTime(2026, 2, 11, 13, 0),
            'Operating Systems',
          ),
        ]),
        onTap: (_) => tapCount++,
      ),
    );

    await tester.pumpAndSettle();
    expect(find.byType(ScheduleCurrentTimeIndicator), findsOneWidget);

    await tester.tap(find.text('Operating Systems'));
    await tester.pump();

    expect(tapCount, 1);
  });
}

Widget _buildApp({
  required DateTime now,
  Schedule? schedule,
  Brightness brightness = Brightness.light,
  ValueNotifier<ScheduleViewport>? viewport,
  void Function(ScheduleEntry)? onTap,
}) {
  return MaterialApp(
    theme: ThemeData(brightness: brightness),
    localizationsDelegates: const [
      LocalizationDelegate(),
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('en'), Locale('de')],
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 360,
          height: 680,
          child: ScheduleWidget(
            schedule: schedule ?? Schedule(),
            displayStart: DateTime(2026, 2, 9),
            displayEnd: DateTime(2026, 2, 13),
            onScheduleEntryTap: onTap ?? (_) {},
            now: now,
            viewportListenable: viewport,
            displayStartHour: 7.0,
            displayEndHour: 19.0,
          ),
        ),
      ),
    ),
  );
}

ScheduleEntry _entry(DateTime start, DateTime end, String title) {
  return ScheduleEntry(
    start: start,
    end: end,
    title: title,
    details: 'Details',
    professor: 'Prof',
    room: 'R1',
    type: ScheduleEntryType.Class,
  );
}
