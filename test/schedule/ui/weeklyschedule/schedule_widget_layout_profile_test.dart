import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/widgets/schedule_entry_widget.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/widgets/schedule_grid.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/widgets/schedule_render_data.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/widgets/schedule_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('grid cells painter repaints only when layout or range changes', () {
    final cells = ScheduleGridCellsPainter(7, 19, 52, 5, Colors.white);
    expect(
      cells.shouldRepaint(ScheduleGridCellsPainter(7, 19, 52, 5, Colors.white)),
      isFalse,
    );
    expect(
      cells.shouldRepaint(ScheduleGridCellsPainter(7, 20, 52, 5, Colors.white)),
      isTrue,
    );
    expect(
      cells.shouldRepaint(ScheduleGridCellsPainter(7, 19, 72, 5, Colors.white)),
      isTrue,
    );
    expect(
      cells.shouldRepaint(ScheduleGridCellsPainter(7, 19, 52, 6, Colors.white)),
      isTrue,
    );
    expect(
      cells.shouldRepaint(ScheduleGridCellsPainter(7, 19, 52, 5, Colors.black)),
      isTrue,
    );
  });

  testWidgets('weekly layers have independent repaint boundaries', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildApp(width: 360, height: 680, now: DateTime(2026, 2, 11, 12)),
    );

    final gridLayer = find.byKey(const ValueKey<String>('schedule-grid-layer'));
    expect(gridLayer, findsOneWidget);
    expect(
      find.descendant(of: gridLayer, matching: find.byType(RepaintBoundary)),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('schedule-entry-layer')),
      findsOneWidget,
    );
    expect(
      tester.widget<RepaintBoundary>(
        find.byKey(const ValueKey<String>('schedule-entry-layer')),
      ),
      isA<RepaintBoundary>(),
    );
    expect(
      find.byKey(const ValueKey<String>('schedule-past-overlay-layer')),
      findsNothing,
    );
    expect(
      find.byKey(
        const ValueKey<String>('schedule-current-time-indicator-layer'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('schedule-grid-cells')),
      findsOneWidget,
    );
  });

  testWidgets('compact layout aligns adjacent day event cards with cell gap', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildApp(
        width: 360,
        height: 680,
        schedule: Schedule.fromList([
          _entry(DateTime(2026, 2, 9, 9), DateTime(2026, 2, 9, 10), 'A'),
          _entry(DateTime(2026, 2, 10, 9), DateTime(2026, 2, 10, 10), 'B'),
        ]),
      ),
    );

    final entryA = find.ancestor(
      of: find.text('A'),
      matching: find.byType(ScheduleEntryWidget),
    );
    final entryB = find.ancestor(
      of: find.text('B'),
      matching: find.byType(ScheduleEntryWidget),
    );

    final aRect = tester.getRect(entryA);
    final bRect = tester.getRect(entryB);
    final gap = bRect.left - aRect.right;
    expect(gap, closeTo(ScheduleGrid.cellGap, 0.1));
  });

  testWidgets('compact layout keeps overlap cards visually separated', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildApp(
        width: 360,
        height: 680,
        schedule: Schedule.fromList([
          _entry(DateTime(2026, 2, 9, 9), DateTime(2026, 2, 9, 11), 'C1'),
          _entry(
            DateTime(2026, 2, 9, 9, 30),
            DateTime(2026, 2, 9, 10, 30),
            'C2',
          ),
        ]),
      ),
    );

    final entryC1 = find.ancestor(
      of: find.text('C1'),
      matching: find.byType(ScheduleEntryWidget),
    );
    final entryC2 = find.ancestor(
      of: find.text('C2'),
      matching: find.byType(ScheduleEntryWidget),
    );

    final rect1 = tester.getRect(entryC1);
    final rect2 = tester.getRect(entryC2);
    final left = rect1.left <= rect2.left ? rect1 : rect2;
    final right = rect1.left <= rect2.left ? rect2 : rect1;
    final gap = right.left - left.right;
    expect(gap, greaterThanOrEqualTo(0.2));
  });

  test('ScheduleGridLayout.forWidth selects compact and wide profiles', () {
    final compact = ScheduleGridLayout.forWidth(width: 360, days: 5);
    final wide = ScheduleGridLayout.forWidth(width: 800, days: 5);

    expect(compact.compactPhone, isTrue);
    expect(wide.compactPhone, isFalse);
    expect(compact.timeLabelsWidth, greaterThan(0));
    expect(compact.timeLabelsWidth, lessThan(wide.timeLabelsWidth));
    expect(compact.dayLabelsHeight, lessThan(wide.dayLabelsHeight));
  });

  testWidgets(
    'animated viewport layer matches static entry geometry and repaint boundaries',
    (tester) async {
      final schedule = Schedule.fromList([
        _entry(DateTime(2026, 2, 9, 9), DateTime(2026, 2, 9, 11), 'E1'),
        _entry(DateTime(2026, 2, 9, 9, 30), DateTime(2026, 2, 9, 10, 30), 'E2'),
        _entry(DateTime(2026, 2, 10, 10), DateTime(2026, 2, 10, 12), 'E3'),
      ]);
      const viewportValue = ScheduleViewport(startHour: 7, endHour: 19);
      final viewport = ValueNotifier<ScheduleViewport>(viewportValue);
      addTearDown(viewport.dispose);

      await tester.pumpWidget(
        _buildApp(
          width: 360,
          height: 680,
          now: DateTime(2026, 2, 11, 12),
          schedule: schedule,
        ),
      );
      final staticRects = <String, Rect>{
        for (final title in ['E1', 'E2', 'E3'])
          title: tester.getRect(
            find.ancestor(
              of: find.text(title),
              matching: find.byType(ScheduleEntryWidget),
            ),
          ),
      };

      await tester.pumpWidget(
        _buildApp(
          width: 360,
          height: 680,
          now: DateTime(2026, 2, 11, 12),
          schedule: schedule,
          viewportListenable: viewport,
          targetViewport: viewportValue,
        ),
      );

      for (final key in const [
        'schedule-grid-layer',
        'schedule-grid-cells',
        'schedule-entry-layer',
        'schedule-label-layer',
        'schedule-current-time-indicator-layer',
      ]) {
        expect(find.byKey(ValueKey<String>(key)), findsOneWidget);
      }

      for (final title in ['E1', 'E2', 'E3']) {
        final animatedRect = tester.getRect(
          find.ancestor(
            of: find.text(title),
            matching: find.byType(ScheduleEntryWidget),
          ),
        );
        expect(animatedRect.left, closeTo(staticRects[title]!.left, 0.01));
        expect(animatedRect.top, closeTo(staticRects[title]!.top, 0.01));
        expect(animatedRect.width, closeTo(staticRects[title]!.width, 0.01));
        expect(animatedRect.height, closeTo(staticRects[title]!.height, 0.01));
      }

      // Updating the viewport notifier repositions entries in the animated path.
      viewport.value = const ScheduleViewport(startHour: 7, endHour: 22);
      await tester.pump();
      final resizedTop = tester
          .getRect(
            find.ancestor(
              of: find.text('E3'),
              matching: find.byType(ScheduleEntryWidget),
            ),
          )
          .top;
      expect(resizedTop, lessThan(staticRects['E3']!.top));
    },
  );
}

Widget _buildApp({
  required double width,
  required double height,
  DateTime? now,
  Schedule? schedule,
  ValueNotifier<ScheduleViewport>? viewportListenable,
  ScheduleViewport? targetViewport,
}) {
  return MaterialApp(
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
          width: width,
          height: height,
          child: ScheduleWidget(
            schedule: schedule ?? Schedule(),
            displayStart: DateTime(2026, 2, 9),
            displayEnd: DateTime(2026, 2, 13),
            onScheduleEntryTap: (_) {},
            now: now ?? DateTime(2026, 2, 11, 12),
            displayStartHour: 7.0,
            displayEndHour: 19.0,
            viewportListenable: viewportListenable,
            targetViewport: targetViewport,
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
