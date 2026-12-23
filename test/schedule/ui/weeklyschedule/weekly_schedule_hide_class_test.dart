import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/business/schedule_rename_reconciler.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/data/schedule_entry_repository.dart';
import 'package:dualmate/schedule/data/schedule_query_information_repository.dart';
import 'package:dualmate/schedule/data/timetable_repository.dart';
import 'package:dualmate/schedule/model/pending_timetable_rename.dart';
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

import '../../../support/class_title_finder.dart';

void main() {
  testWidgets('hiding a class and undo update the cached week while offline', (
    tester,
  ) async {
    final entries = [_entry('Algorithms', 8, 10), _entry('Databases', 11, 13)];
    final timetables = _Timetables([
      TimetableConfiguration(
        id: 'ical:main',
        label: 'TINF25B4',
        type: ScheduleSourceType.Ical,
        value: 'https://example.com/main.ics',
        includeAll: true,
      ),
    ]);
    final entryRepo = _Entries(entries);
    final queryRepo = _Queries();
    final remote = _Source(entries);
    final sourceProvider = ScheduleSourceProvider(_Prefs(), true, timetables)
      ..usePerformanceFixtureSource(remote);
    await sourceProvider.setupScheduleSource();

    final scheduleProvider = ScheduleProvider(
      sourceProvider,
      entryRepo,
      queryRepo,
      _Prefs(),
      timetables,
    );

    final viewModel = WeeklyScheduleViewModel(
      scheduleProvider,
      sourceProvider,
      nowProvider: () => DateTime(2026, 6, 24, 10, 0),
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

    remote.offline = true;
    await tester.tap(findClassTitle('Algorithms'));
    await tester.pumpAndSettle();
    expect(find.byType(ScheduleEntryDetailBottomSheet), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('hide-class-button')));
    await tester.pumpAndSettle();

    expect(find.byType(ScheduleEntryDetailBottomSheet), findsNothing);
    expect(findClassTitle('Algorithms'), findsNothing);
    expect(findClassTitle('Databases'), findsOneWidget);
    expect(timetables.sources.single.includes('Algorithms'), isFalse);
    expect(find.text('Algorithms hidden'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(timetables.sources.single.includes('Algorithms'), isTrue);
    expect(findClassTitle('Algorithms'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    viewModel.dispose();
  });
}

ScheduleEntry _entry(String title, int startHour, int endHour) => ScheduleEntry(
  start: DateTime(2026, 6, 24, startHour, 0),
  end: DateTime(2026, 6, 24, endHour, 0),
  title: title,
  details: '',
  professor: '',
  room: 'A101',
  type: ScheduleEntryType.Class,
  sourceIdentity: 'ical:main',
);

class _Timetables implements TimetableRepository {
  List<TimetableConfiguration> sources;
  int revision = 1;
  _Timetables(this.sources);
  @override
  Future<List<TimetableConfiguration>> load() async => sources;
  @override
  Future<TimetableSnapshot> loadSnapshot() async =>
      TimetableSnapshot(sources, revision);
  @override
  Future<void> save(
    List<TimetableConfiguration> next, {
    List<ScheduleEntry> seedEntries = const [],
  }) async {
    sources = next;
    revision += 1;
  }

  @override
  Future<PreviousScheduleWindow> persistSchedule(
    Schedule s,
    DateTime a,
    DateTime b,
    int r,
  ) async => (
    schedule: Schedule(),
    coverage: <ScheduleQueryInformation>[],
    previousSources: const <TimetableConfiguration>[],
    currentSources: const <TimetableConfiguration>[],
    reconciliation: const ScheduleRenameReconciliationResult(),
    pendingRenamesChanged: false,
  );
  @override
  Future<List<PendingTimetableRename>> loadPendingRenames() async => const [];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Entries implements ScheduleEntryRepository {
  final List<ScheduleEntry> entries;
  _Entries(this.entries);
  @override
  Future<Schedule> queryScheduleBetweenDates(DateTime s, DateTime e) async =>
      Schedule.fromList(
        entries
            .where((x) => !x.start.isBefore(s) && x.start.isBefore(e))
            .toList(),
      );
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Queries implements ScheduleQueryInformationRepository {
  @override
  Future<List<ScheduleQueryInformation>> getQueryInformationBetweenDates(
    DateTime s,
    DateTime e,
  ) async => const [];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Source implements ScheduleSource {
  final List<ScheduleEntry> entries;
  bool offline = false;
  _Source(this.entries);
  @override
  bool canQuery() => true;
  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? token,
  ]) async {
    if (offline) throw ScheduleQueryFailedException(StateError('offline'));
    return ScheduleQueryResult(Schedule.fromList(entries), const []);
  }
}

class _Prefs implements PreferencesProvider {
  @override
  Future<bool> getPrettifySchedule() async => false;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
