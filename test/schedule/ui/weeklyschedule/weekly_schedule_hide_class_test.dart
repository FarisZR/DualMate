import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/data/schedule_entry_repository.dart';
import 'package:dualmate/schedule/data/schedule_filter_repository.dart';
import 'package:dualmate/schedule/data/schedule_query_information_repository.dart';
import 'package:dualmate/schedule/data/timetable_repository.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_information.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/model/timetable_configuration.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:dualmate/schedule/ui/viewmodels/weekly_schedule_view_model.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/schedule_entry_detail_bottom_sheet.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/weekly_schedule_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets(
    'hiding a class from the details sheet removes it and supports undo',
    (tester) async {
      final now = DateTime(2026, 6, 24, 10, 0);
      final entries = [
        ScheduleEntry(
          start: DateTime(2026, 6, 24, 8, 0),
          end: DateTime(2026, 6, 24, 10, 0),
          title: 'Algorithms',
          details: 'Room 101',
          professor: 'Prof. Knuth',
          room: 'A101',
          type: ScheduleEntryType.Class,
          sourceIdentity: 'ical:main',
        ),
        ScheduleEntry(
          start: DateTime(2026, 6, 24, 11, 0),
          end: DateTime(2026, 6, 24, 13, 0),
          title: 'Databases',
          details: '',
          professor: 'Prof. Codd',
          room: 'B202',
          type: ScheduleEntryType.Class,
          sourceIdentity: 'ical:main',
        ),
      ];

      final timetables = _InMemoryTimetableRepository([
        TimetableConfiguration(
          id: 'ical:main',
          label: 'TINF25B4',
          type: ScheduleSourceType.Ical,
          value: 'https://example.com/main.ics',
          includeAll: true,
        ),
      ]);
      final entryRepository = _InMemoryEntryRepository(entries);
      final queryRepository = _InMemoryQueryRepository();
      final sourceProvider = ScheduleSourceProvider(
        _FakePreferencesProvider(),
        true,
        entryRepository,
        queryRepository,
        timetableRepository: timetables,
      );
      sourceProvider.usePerformanceFixtureSource(_StaticSource(entries));
      await sourceProvider.setupScheduleSource();

      final scheduleProvider = ScheduleProvider(
        sourceProvider,
        entryRepository,
        queryRepository,
        _FakePreferencesProvider(),
        _FakeFilterRepository(),
        timetables: timetables,
      );
      sourceProvider.addDidChangeScheduleSourceCallback(
        (_, __) => scheduleProvider.invalidateScheduleCache(),
      );

      final viewModel = WeeklyScheduleViewModel(
        scheduleProvider,
        sourceProvider,
        nowProvider: () => now,
      );
      await viewModel.initialize();

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: const [Locale('en'), Locale('de')],
          localizationsDelegates: const [
            LocalizationDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: ChangeNotifierProvider<WeeklyScheduleViewModel>.value(
              value: viewModel,
              child: const WeeklySchedulePage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Algorithms'), findsOneWidget);
      expect(find.text('Databases'), findsOneWidget);

      await tester.tap(find.text('Algorithms'));
      await tester.pumpAndSettle();

      expect(find.byType(ScheduleEntryDetailBottomSheet), findsOneWidget);
      expect(find.byKey(const ValueKey('hide-class-button')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('hide-class-button')));
      await tester.pumpAndSettle();

      expect(find.byType(ScheduleEntryDetailBottomSheet), findsNothing);
      expect(find.text('Algorithms'), findsNothing);
      expect(find.text('Databases'), findsOneWidget);
      expect(timetables.sources.single.includes('Algorithms'), isFalse);
      expect(find.text('Algorithms hidden'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(timetables.sources.single.includes('Algorithms'), isTrue);
      expect(find.text('Algorithms'), findsOneWidget);
      expect(find.text('Databases'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      viewModel.dispose();
    },
  );
}

class _InMemoryTimetableRepository implements TimetableRepository {
  List<TimetableConfiguration> sources;
  int revision = 1;

  _InMemoryTimetableRepository(this.sources);

  @override
  Future<List<TimetableConfiguration>> load() async => sources;

  @override
  Future<TimetableSnapshot> loadSnapshot() async =>
      TimetableSnapshot(sources, revision);

  @override
  Future<void> save(List<TimetableConfiguration> next) async {
    sources = next;
    revision += 1;
  }

  @override
  Future<void> persistSchedule(
    Schedule schedule,
    DateTime start,
    DateTime end,
    int expectedRevision,
  ) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _InMemoryEntryRepository implements ScheduleEntryRepository {
  final List<ScheduleEntry> entries;

  _InMemoryEntryRepository(this.entries);

  @override
  Future<Schedule> queryScheduleBetweenDates(
    DateTime start,
    DateTime end,
  ) async {
    return Schedule.fromList(
      entries
          .where((e) => !e.start.isBefore(start) && e.start.isBefore(end))
          .toList(),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _InMemoryQueryRepository implements ScheduleQueryInformationRepository {
  @override
  Future<List<ScheduleQueryInformation>> getQueryInformationBetweenDates(
    DateTime start,
    DateTime end,
  ) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StaticSource implements ScheduleSource {
  final List<ScheduleEntry> entries;

  _StaticSource(this.entries);

  @override
  bool canQuery() => true;

  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? token,
  ]) async => ScheduleQueryResult(Schedule.fromList(entries), const []);
}

class _FakePreferencesProvider implements PreferencesProvider {
  @override
  Future<bool> getPrettifySchedule() async => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFilterRepository implements ScheduleFilterRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
