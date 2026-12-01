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
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  _incompleteBannerTest();
  for (final (url, offersBrowser) in [
    (null, false),
    ('webcal://example.com/a.ics', false),
    ('https://rapla.example/week', true),
  ]) {
    testWidgets('incomplete schedule browser action for $url', (tester) async {
      final provider = _OfflineProvider()
        ..online = true
        ..incomplete = true
        ..url = url;
      final model = WeeklyScheduleViewModel(
        provider,
        _SourceProvider(),
        nowProvider: () => DateTime(2026, 12, 1, 10),
      );
      await tester.pumpWidget(_wrap(model));
      await tester.runAsync(model.refreshVisibleWeek);
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.text('View in browser'),
        offersBrowser ? findsOneWidget : findsNothing,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      model.dispose();
    });
  }

  testWidgets('an empty week that failed to load explains itself and retries', (
    tester,
  ) async {
    final provider = _OfflineProvider();
    final viewModel = WeeklyScheduleViewModel(
      provider,
      _SourceProvider(),
      nowProvider: () => DateTime(2026, 12, 1, 10),
    );
    await tester.runAsync(() async {
      await viewModel.openWeekContaining(DateTime(2026, 11, 30));
      await viewModel.refreshVisibleWeek();
    });

    await tester.pumpWidget(_wrap(viewModel));
    await tester.pump();

    final notice = find.text("Couldn't load this week. Check your connection.");
    expect(notice, findsOneWidget);
    expect(find.text('No connection!'), findsNothing);

    provider.online = true;
    await tester.tap(find.text('Retry'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    expect(notice, findsNothing);
    expect(find.text('Math'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    viewModel.dispose();
  });
}

void _incompleteBannerTest() {
  testWidgets('a partially loaded week keeps its classes and a warning', (
    tester,
  ) async {
    final provider = _OfflineProvider()
      ..online = true
      ..incomplete = true;
    final viewModel = WeeklyScheduleViewModel(
      provider,
      _SourceProvider(),
      nowProvider: () => DateTime(2026, 12, 1, 10),
    );
    await tester.runAsync(() async {
      await viewModel.openWeekContaining(DateTime(2026, 11, 30));
      await viewModel.refreshVisibleWeek();
    });

    await tester.pumpWidget(_wrap(viewModel));
    await tester.pump();

    final banner = find.byKey(const ValueKey('weekly_week_incomplete'));
    expect(banner, findsOneWidget);
    expect(find.text('Some classes may be missing.'), findsOneWidget);
    expect(find.text('Math'), findsOneWidget);

    provider.incomplete = false;
    await tester.tap(find.descendant(of: banner, matching: find.text('Retry')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    expect(banner, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    viewModel.dispose();
  });
}

Widget _wrap(WeeklyScheduleViewModel viewModel) =>
    ChangeNotifierProvider<WeeklyScheduleViewModel>.value(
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

class _OfflineProvider implements ScheduleProvider {
  bool online = false;
  bool incomplete = false;
  String? url;

  @override
  Future<Schedule> getCachedSchedule(DateTime start, DateTime end) async =>
      Schedule();

  @override
  Future<DateTime?> getLastQueryTimeForWindow(DateTime s, DateTime e) async =>
      null;

  @override
  Future<ScheduleQueryResult> getUpdatedSchedule(
    DateTime start,
    DateTime end,
    CancellationToken cancellationToken, {
    ScheduleRefreshOrigin origin = ScheduleRefreshOrigin.userBrowsing,
  }) async {
    if (!online) throw ScheduleQueryFailedException(StateError('offline'));
    return ScheduleQueryResult(
      Schedule.fromList([
        ScheduleEntry(
          start: DateTime(2026, 12, 1, 9),
          end: DateTime(2026, 12, 1, 10),
          title: 'Math',
          details: '',
          professor: '',
          room: '',
          type: ScheduleEntryType.Class,
        ),
      ])..urls.addAll([if (url case final page?) page]),
      [
        if (incomplete)
          ParseError.missingRange('extra feed down', StackTrace.current),
      ],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected call: $invocation');
}

class _SourceProvider implements ScheduleSourceProvider {
  @override
  ScheduleSource get currentScheduleSource => _Source();

  @override
  bool didSetupCorrectly() => true;

  @override
  void addDidChangeScheduleSourceCallback(OnDidChangeScheduleSource c) {}

  @override
  void removeDidChangeScheduleSourceCallback(OnDidChangeScheduleSource c) {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected call: $invocation');
}

class _Source implements ScheduleSource {
  @override
  bool canQuery() => true;

  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? token,
  ]) async => ScheduleQueryResult(Schedule(), const []);
}
