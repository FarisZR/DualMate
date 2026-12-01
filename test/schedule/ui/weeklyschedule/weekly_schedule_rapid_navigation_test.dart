import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:dualmate/schedule/ui/viewmodels/weekly_schedule_view_model.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/weekly_schedule_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  for (final cacheDelay in const <Duration>[
    Duration.zero,
    Duration(milliseconds: 40),
    Duration(milliseconds: 150),
    Duration(milliseconds: 400),
  ]) {
    testWidgets('rapid next taps keep header, model and grid on one week '
        '(cache delay ${cacheDelay.inMilliseconds}ms)', (tester) async {
      final now = DateTime(2026, 12, 1, 10);
      final viewModel = WeeklyScheduleViewModel(
        _DelayedScheduleProvider(<ScheduleEntry>[
          for (var week = 0; week < 8; week++)
            _entry(DateTime(2026, 11, 30 + week * 7), 'WEEK_$week'),
        ], cacheDelay),
        _FakeScheduleSourceProvider(),
        nowProvider: () => now,
      );
      await tester.runAsync(
        () => viewModel.updateSchedule(
          DateTime(2026, 11, 30),
          DateTime(2026, 12, 7),
          force: true,
        ),
      );

      await tester.pumpWidget(_wrapWithApp(viewModel));
      await tester.pump();

      for (var tap = 0; tap < 5; tap++) {
        await tester.tap(find.byTooltip('Next week'));
        await _pumpFrames(tester, const Duration(milliseconds: 280));
      }
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      final pageView = tester.widget<PageView>(
        find.byKey(const ValueKey<String>('weekly_schedule_page_view')),
      );
      final page = pageView.controller!.page!.round();
      expect(page, 10005);
      expect(viewModel.currentDateStart, DateTime(2027, 1, 4));
      expect(find.text('4 Jan - 10 Jan'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('weekly_current_week_button')),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      viewModel.dispose();
    });
  }

  testWidgets(
    'taps that each settle before the next keep header on the pager week',
    (tester) async {
      final now = DateTime(2026, 12, 1, 10);
      final viewModel = WeeklyScheduleViewModel(
        _DelayedScheduleProvider(
          const <ScheduleEntry>[],
          const Duration(milliseconds: 400),
        ),
        _FakeScheduleSourceProvider(),
        nowProvider: () => now,
      );

      await tester.pumpWidget(_wrapWithApp(viewModel));
      await tester.pump();

      for (var tap = 0; tap < 5; tap++) {
        await tester.tap(find.byTooltip('Next week'));
        await _pumpFrames(tester, const Duration(milliseconds: 340));
      }
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(viewModel.currentDateStart, DateTime(2027, 1, 4));
      expect(find.text('4 Jan - 10 Jan'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      viewModel.dispose();
    },
  );

  testWidgets(
    'deferred initialization does not pull the header back to today',
    (tester) async {
      final now = DateTime(2026, 12, 1, 10);
      final viewModel = WeeklyScheduleViewModel(
        _DelayedScheduleProvider(
          const <ScheduleEntry>[],
          const Duration(milliseconds: 60),
        ),
        _FakeScheduleSourceProvider(),
        nowProvider: () => now,
      );
      await tester.runAsync(viewModel.prepareCachedSchedule);

      await tester.pumpWidget(_wrapWithApp(viewModel));
      await tester.pump();

      for (var tap = 0; tap < 5; tap++) {
        await tester.tap(find.byTooltip('Next week'));
        await _pumpFrames(tester, const Duration(milliseconds: 280));
      }
      await tester.pumpAndSettle();

      // Weekly initialization runs at idle priority after the section appears,
      // so on a slow phone it can land after the student already paged ahead.
      unawaitedInit(viewModel);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      final controller = tester
          .widget<PageView>(
            find.byKey(const ValueKey<String>('weekly_schedule_page_view')),
          )
          .controller!;
      expect(controller.page!.round(), 10005);
      expect(viewModel.currentDateStart, DateTime(2027, 1, 4));
      expect(find.text('4 Jan - 10 Jan'), findsOneWidget);

      await tester.pump(const Duration(seconds: 9));
      await tester.pumpAndSettle();
      expect(viewModel.currentDateStart, DateTime(2027, 1, 4));
      expect(find.text('4 Jan - 10 Jan'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      viewModel.dispose();
    },
  );

  testWidgets('renders a Sunday class in the week grid', (tester) async {
    final viewModel = WeeklyScheduleViewModel(
      _DelayedScheduleProvider(<ScheduleEntry>[
        _entry(DateTime(2026, 12, 5), 'Saturday lab'),
        _entry(DateTime(2026, 12, 6), 'Sunday lab'),
      ], Duration.zero),
      _FakeScheduleSourceProvider(),
      nowProvider: () => DateTime(2026, 12, 1, 10),
    );
    await tester.runAsync(
      () => viewModel.updateSchedule(
        DateTime(2026, 11, 30),
        DateTime(2026, 12, 7),
        force: true,
      ),
    );

    await tester.pumpWidget(_wrapWithApp(viewModel));
    await tester.pumpAndSettle();

    expect(find.text('Saturday lab'), findsOneWidget);
    expect(find.text('Sunday lab'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    viewModel.dispose();
  });

  testWidgets('largest font size keeps hour labels on one line', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(904, 2316);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final viewModel = WeeklyScheduleViewModel(
      _DelayedScheduleProvider(<ScheduleEntry>[
        _entry(DateTime(2026, 11, 30), 'Theoretische Informatik III'),
      ], Duration.zero),
      _FakeScheduleSourceProvider(),
      nowProvider: () => DateTime(2026, 12, 1, 10),
    );
    await tester.runAsync(
      () => viewModel.updateSchedule(
        DateTime(2026, 11, 30),
        DateTime(2026, 12, 7),
        force: true,
      ),
    );

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(344, 882),
          textScaler: TextScaler.linear(2.0),
        ),
        child: _wrapWithApp(viewModel),
      ),
    );
    await tester.pumpAndSettle();

    final axis = find.byKey(const ValueKey<String>('weekly_fixed_hour_axis'));
    final label = find.descendant(of: axis, matching: find.text('10:00'));
    expect(label, findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(label);
    // One line of text: wrapping "10:0" / "0" would double the height.
    expect(
      paragraph.size.height,
      lessThan(
        paragraph.getFullHeightForCaret(const TextPosition(offset: 0)) * 1.5,
      ),
    );
    expect(
      tester.getSize(axis).width,
      greaterThanOrEqualTo(paragraph.size.width),
    );
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    viewModel.dispose();
  });

  testWidgets('alternating arrows and swipes settle on one committed week', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 1, 10);
    final viewModel = WeeklyScheduleViewModel(
      _DelayedScheduleProvider(
        const <ScheduleEntry>[],
        const Duration(milliseconds: 120),
      ),
      _FakeScheduleSourceProvider(),
      nowProvider: () => now,
    );

    await tester.pumpWidget(_wrapWithApp(viewModel));
    await tester.pump();

    final pager = find.byKey(
      const ValueKey<String>('weekly_schedule_page_view'),
    );
    await tester.tap(find.byTooltip('Next week'));
    await _pumpFrames(tester, const Duration(milliseconds: 150));
    await tester.fling(pager, const Offset(-420, 0), 1400);
    await _pumpFrames(tester, const Duration(milliseconds: 100));
    await tester.tap(find.byTooltip('Next week'));
    await _pumpFrames(tester, const Duration(milliseconds: 90));
    await tester.tap(find.byTooltip('Previous week'));
    await _pumpFrames(tester, const Duration(milliseconds: 60));
    await tester.fling(pager, const Offset(-420, 0), 1400);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    final controller = tester.widget<PageView>(pager).controller!;
    final page = controller.page!.round();
    final expectedStart = DateTime(
      2026,
      11,
      30,
    ).add(Duration(days: 7 * (page - 10000)));
    expect(viewModel.currentDateStart, expectedStart);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    viewModel.dispose();
  });
}

void unawaitedInit(WeeklyScheduleViewModel viewModel) {
  viewModel.initialize();
}

Future<void> _pumpFrames(WidgetTester tester, Duration total) async {
  const frame = Duration(milliseconds: 16);
  var elapsed = Duration.zero;
  while (elapsed < total) {
    await tester.pump(frame);
    elapsed += frame;
  }
}

Widget _wrapWithApp(WeeklyScheduleViewModel viewModel) {
  return ChangeNotifierProvider<WeeklyScheduleViewModel>.value(
    value: viewModel,
    child: MaterialApp(
      localizationsDelegates: const [
        LocalizationDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('en'), Locale('de')],
      home: const Scaffold(body: WeeklySchedulePage()),
    ),
  );
}

ScheduleEntry _entry(DateTime day, String title) {
  return ScheduleEntry(
    start: DateTime(day.year, day.month, day.day, 9),
    end: DateTime(day.year, day.month, day.day, 10),
    title: title,
    details: 'Lecture',
    professor: 'Prof',
    room: 'R1',
    type: ScheduleEntryType.Class,
  );
}

class _DelayedScheduleProvider implements ScheduleProvider {
  final List<ScheduleEntry> _entries;
  final Duration _delay;

  _DelayedScheduleProvider(this._entries, this._delay);

  @override
  Future<Schedule> getCachedSchedule(DateTime start, DateTime end) async {
    if (_delay > Duration.zero) {
      await Future<void>.delayed(_delay);
    }
    final entries = _entries.where((entry) {
      return start.isBefore(entry.end) && end.isAfter(entry.start);
    }).toList();
    return Schedule.fromList(entries);
  }

  @override
  Future<DateTime?> getLastQueryTimeForWindow(
    DateTime start,
    DateTime end,
  ) async => DateTime(2026, 12, 1, 9);

  @override
  Future<ScheduleQueryResult> getUpdatedSchedule(
    DateTime start,
    DateTime end,
    CancellationToken cancellationToken, {
    ScheduleRefreshOrigin origin = ScheduleRefreshOrigin.userBrowsing,
  }) async {
    return ScheduleQueryResult(await getCachedSchedule(start, end), const []);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnsupportedError('Unexpected ScheduleProvider call: $invocation');
  }
}

class _FakeScheduleSourceProvider implements ScheduleSourceProvider {
  final ScheduleSource _source = _FakeScheduleSource();

  @override
  ScheduleSource get currentScheduleSource => _source;

  @override
  bool didSetupCorrectly() => true;

  @override
  void addDidChangeScheduleSourceCallback(OnDidChangeScheduleSource callback) {}

  @override
  void removeDidChangeScheduleSourceCallback(
    OnDidChangeScheduleSource callback,
  ) {}

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnsupportedError(
      'Unexpected ScheduleSourceProvider call: $invocation',
    );
  }
}

class _FakeScheduleSource implements ScheduleSource {
  @override
  bool canQuery() => true;

  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? cancellationToken,
  ]) async {
    return ScheduleQueryResult(Schedule(), const []);
  }
}
