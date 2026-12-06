import 'dart:ui' as ui;

import 'package:dualmate/common/data/preferences/app_theme_enum.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/colors.dart';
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
import 'package:dualmate/schedule/ui/weeklyschedule/timetable_rename_review_sheet.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/weekly_schedule_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  const sourceId = 'rapla:b6';
  final weekAnchor = DateTime(2026, 12, 8, 8);
  const sheetKey = ValueKey<String>('timetable_rename_review_sheet');
  const handleKey = ValueKey<String>('timetable_rename_drag_handle');

  PendingTimetableRename candidate(String oldTitle, String newTitle, DateTime start) =>
      PendingTimetableRename(
        sourceIdentity: sourceId,
        oldTitle: oldTitle,
        newTitle: newTitle,
        candidateStart: start,
        candidateEnd: start.add(const Duration(hours: 2)),
        createdAt: weekAnchor,
      );

  Widget wrapApp(
    Widget child, {
    Locale locale = const Locale('en'),
    AppTheme theme = AppTheme.Dark,
  }) => MaterialApp(
    locale: locale,
    supportedLocales: const [Locale('en'), Locale('de')],
    localizationsDelegates: const [
      LocalizationDelegate(),
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: ColorPalettes.buildTheme(theme),
    home: Scaffold(body: child),
  );

  Future<({WeeklyScheduleViewModel vm, _ScriptedSource remote})> mountPage(
    WidgetTester tester,
    String initialTitle,
    ScheduleEntryType type,
  ) async {
    final timetables = _MemoryTimetables([
      TimetableConfiguration(
        id: sourceId,
        label: 'B6',
        type: ScheduleSourceType.Ical,
        value: 'https://example.com/b6.ics',
        includeAll: false,
        exceptions: {initialTitle},
      ),
    ]);
    final remote = _ScriptedSource()..entries = [_entry(initialTitle, type)];
    final prefs = _Prefs();
    final sources = ScheduleSourceProvider(prefs, true, timetables)
      ..usePerformanceFixtureSource(remote);
    await sources.setupScheduleSource();
    final provider = ScheduleProvider(
      sources,
      _MemoryEntries(timetables),
      _MemoryQueries(),
      prefs,
      timetables,
    );
    await provider.getUpdatedSchedule(
      DateTime(2026, 12, 7),
      DateTime(2026, 12, 14),
      CancellationToken(),
    );
    final vm = WeeklyScheduleViewModel(provider, sources, nowProvider: () => weekAnchor);
    await vm.initialize();
    await tester.pumpWidget(
      wrapApp(
        ChangeNotifierProvider<WeeklyScheduleViewModel>.value(
          value: vm,
          child: const WeeklySchedulePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (vm: vm, remote: remote);
  }

  testWidgets('auto-kept rename shows floating SnackBar with Undo that reverts selection', (tester) async {
    final s = await mountPage(tester, 'Klausur Netztechnik  KA-TINF25B6', ScheduleEntryType.Exam);
    expect(find.text('Klausur Netztechnik  KA-TINF25B6'), findsOneWidget);

    s.remote.entries = [_entry('Klausur Netztechnik', ScheduleEntryType.Exam)];
    await s.vm.refreshVisibleWeek();
    await tester.pumpAndSettle();

    expect(find.text('Klausur Netztechnik'), findsOneWidget);
    expect(find.text('Kept "Klausur Netztechnik" (renamed)'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Klausur Netztechnik'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    s.vm.dispose();
  });

  testWidgets('uncertain rename shows M3 Standard Bottom Sheet and collapse/Show work', (tester) async {
    final s = await mountPage(tester, 'Software Engineering', ScheduleEntryType.Class);

    s.remote.entries = [_entry('SWE Projektblock', ScheduleEntryType.Class)];
    await s.vm.refreshVisibleWeek();
    await tester.pumpAndSettle();

    expect(find.byKey(sheetKey), findsOneWidget);
    expect(find.text('Possible renamed event'), findsOneWidget);
    expect(find.text('SWE Projektblock'), findsNothing);

    await tester.tap(find.byKey(handleKey));
    await tester.pumpAndSettle();
    expect(find.text('Show'), findsNothing);

    await tester.tap(find.byKey(handleKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();

    expect(find.byKey(sheetKey), findsNothing);
    expect(find.text('SWE Projektblock'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    s.vm.dispose();
  });

  for (final scenario in [
    (name: 'phone portrait', size: const Size(390, 844), wide: false),
    (name: 'foldable cover', size: const Size(360, 780), wide: false),
    (name: 'foldable unfolded', size: const Size(673, 841), wide: true),
    (name: 'tablet landscape', size: const Size(1024, 768), wide: true),
    (name: 'compact landscape', size: const Size(780, 360), wide: true),
  ]) {
    testWidgets('TimetableRenameReviewSheet adapts cleanly on ${scenario.name} (de & en)', (tester) async {
      tester.view.physicalSize = scenario.size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final renames = [
        candidate('Klausur Netztechnik  KA-TINF25B6', 'Prüfung NT', DateTime(2026, 12, 9, 9)),
        candidate('Verteilte Systeme', 'Distributed Systems Lab', DateTime(2026, 12, 10, 14)),
      ];

      for (final (locale, theme) in [
        (const Locale('en'), AppTheme.Dark),
        (const Locale('de'), AppTheme.Light),
      ]) {
        await tester.pumpWidget(
          wrapApp(
            Column(
              children: [
                const Expanded(child: SizedBox.expand()),
                TimetableRenameReviewSheet(
                  renames: renames,
                  availableHeight: scenario.size.height,
                  now: weekAnchor,
                  onAccept: (_) async {},
                  onDismiss: (_) async {},
                ),
              ],
            ),
            locale: locale,
            theme: theme,
          ),
        );
        await tester.pumpAndSettle();

        final rect = tester.getRect(find.byKey(sheetKey));
        expect(tester.takeException(), isNull);
        expect(rect.height, lessThan(scenario.size.height * 0.7));
        if (scenario.wide) {
          expect(rect.width, lessThanOrEqualTo(TimetableRenameReviewSheet.maxWideWidth));
          expect(rect.left, greaterThanOrEqualTo(TimetableRenameReviewSheet.wideHorizontalMargin - 0.5));
          expect((scenario.size.width - rect.right - rect.left).abs(), lessThanOrEqualTo(1.0));
        } else {
          expect(rect.width, closeTo(scenario.size.width, 0.5));
        }
      }
    });
  }

  testWidgets('TimetableRenameReviewSheet avoids straddling a foldable hinge', (tester) async {
    const size = Size(824, 840);
    const hingeRect = Rect.fromLTWH(400, 0, 24, 840);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      wrapApp(
        MediaQuery(
          data: const MediaQueryData(
            size: size,
            displayFeatures: [
              ui.DisplayFeature(
                bounds: hingeRect,
                type: ui.DisplayFeatureType.hinge,
                state: ui.DisplayFeatureState.postureFlat,
              ),
            ],
          ),
          child: Column(
            children: [
              const Expanded(child: SizedBox.expand()),
              TimetableRenameReviewSheet(
                renames: [candidate('Software Engineering', 'SWE Projektblock', DateTime(2026, 12, 9, 9))],
                availableHeight: size.height,
                now: weekAnchor,
                onAccept: (_) async {},
                onDismiss: (_) async {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final rect = tester.getRect(find.byKey(sheetKey));
    expect(rect.overlaps(hingeRect), isFalse);
    expect(rect.left, greaterThanOrEqualTo(hingeRect.right));
  });
}

ScheduleEntry _entry(String title, ScheduleEntryType type) => ScheduleEntry(
  sourceIdentity: 'rapla:b6',
  title: title,
  start: DateTime(2026, 12, 8, 9),
  end: DateTime(2026, 12, 8, 11),
  details: '',
  professor: '',
  room: 'E001',
  type: type,
);

class _MemoryTimetables extends Fake implements TimetableRepository {
  List<TimetableConfiguration> sources;
  List<ScheduleEntry> entries = [];
  List<PendingTimetableRename> pending = [];
  final Set<TimetableRenameKey> dismissed = {};
  int revision = 1;
  _MemoryTimetables(this.sources);

  @override
  Future<List<TimetableConfiguration>> load() async => sources;
  @override
  Future<TimetableSnapshot> loadSnapshot() async => TimetableSnapshot(sources, revision);
  @override
  Future<List<PendingTimetableRename>> loadPendingRenames() async => List.of(pending);

  @override
  Future<PreviousScheduleWindow> persistSchedule(Schedule schedule, DateTime start, DateTime end, int rev) async {
    final prev = entries.where((e) => e.end.isAfter(start) && e.start.isBefore(end)).toList();
    final prevSources = List<TimetableConfiguration>.from(sources);
    final rec = ScheduleRenameReconciler().reconcile(
      sources: prevSources,
      previous: Schedule.fromList(prev),
      updated: schedule,
      dismissedKeys: dismissed,
    );
    entries = [...entries.where((e) => !e.end.isAfter(start) || !e.start.isBefore(end)), ...schedule.entries];
    for (final r in rec.autoApplied) {
      sources = [for (final s in sources) s.id == r.sourceIdentity ? s.withModule(r.newTitle, r.included) : s];
    }
    pending = [...pending, ...rec.uncertain];
    return PreviousScheduleWindow(
      schedule: Schedule.fromList(prev),
      coverage: const [],
      previousSources: prevSources,
      currentSources: sources,
      reconciliation: rec,
      pendingRenamesChanged: !rec.isEmpty,
    );
  }

  @override
  Future<void> acceptPendingRename(PendingTimetableRename r) async {
    sources = [for (final s in sources) s.id == r.sourceIdentity ? s.withModule(r.newTitle, true) : s];
    pending.removeWhere((p) => p.sourceIdentity == r.sourceIdentity && (p.oldTitle == r.oldTitle || p.newTitle == r.newTitle));
    revision++;
  }

  @override
  Future<void> dismissPendingRename(PendingTimetableRename r) async {
    dismissed.add(r.key);
    pending.removeWhere((p) => p.key == r.key);
  }

  @override
  Future<void> revertAutoKeptRenames(List<AutoAppliedTimetableRename> renames) async {
    for (final r in renames) {
      dismissed.add(r.key);
      sources = [
        for (final s in sources)
          s.id == r.sourceIdentity ? s.withModule(r.newTitle, false).withModule(r.oldTitle, true) : s,
      ];
    }
    revision++;
  }
}

class _MemoryEntries extends Fake implements ScheduleEntryRepository {
  final _MemoryTimetables _store;
  _MemoryEntries(this._store);
  @override
  Future<Schedule> queryScheduleBetweenDates(DateTime s, DateTime e) async =>
      Schedule.fromList(_store.entries.where((x) => x.end.isAfter(s) && x.start.isBefore(e)).toList());
}

class _MemoryQueries extends Fake implements ScheduleQueryInformationRepository {
  @override
  Future<List<ScheduleQueryInformation>> getQueryInformationBetweenDates(DateTime s, DateTime e) async => const [];
}

class _ScriptedSource implements ScheduleSource {
  List<ScheduleEntry> entries = const [];
  @override
  bool canQuery() => true;
  @override
  Future<ScheduleQueryResult> querySchedule(DateTime from, DateTime to, [CancellationToken? token]) async =>
      ScheduleQueryResult(Schedule.fromList(entries), const []);
}

class _Prefs extends Fake implements PreferencesProvider {
  @override
  Future<bool> getPrettifySchedule() async => false;
}
