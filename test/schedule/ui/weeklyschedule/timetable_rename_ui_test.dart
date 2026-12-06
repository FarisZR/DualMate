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
  final weekAnchor = DateTime(2026, 12, 8, 8, 0);

  Future<
    ({
      WeeklyScheduleViewModel viewModel,
      ScheduleProvider provider,
      _MemoryTimetables timetables,
      _ScriptedSource remote,
    })
  >
  buildStack(Set<String> selected) async {
    final timetables = _MemoryTimetables([
      TimetableConfiguration(
        id: sourceId,
        label: 'B6',
        type: ScheduleSourceType.Ical,
        value: 'https://example.com/b6.ics',
        includeAll: false,
        exceptions: selected,
      ),
    ]);
    final remote = _ScriptedSource();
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
    final viewModel = WeeklyScheduleViewModel(
      provider,
      sources,
      nowProvider: () => weekAnchor,
    );
    return (
      viewModel: viewModel,
      provider: provider,
      timetables: timetables,
      remote: remote,
    );
  }

  Widget wrapApp({
    required Widget child,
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

  testWidgets(
    'auto-kept rename shows floating SnackBar with Undo that reverts selection',
    (tester) async {
      final stack = await buildStack({'Klausur Netztechnik  KA-TINF25B6'});
      stack.remote.entries = [
        _entry('Klausur Netztechnik  KA-TINF25B6', ScheduleEntryType.Exam),
      ];
      await stack.provider.getUpdatedSchedule(
        DateTime(2026, 12, 7),
        DateTime(2026, 12, 14),
        CancellationToken(),
      );
      await stack.viewModel.initialize();

      await tester.pumpWidget(
        wrapApp(
          child: ChangeNotifierProvider<WeeklyScheduleViewModel>.value(
            value: stack.viewModel,
            child: const WeeklySchedulePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Klausur Netztechnik  KA-TINF25B6'), findsOneWidget);

      stack.remote.entries = [
        _entry('Klausur Netztechnik', ScheduleEntryType.Exam),
      ];
      await stack.viewModel.refreshVisibleWeek();
      await tester.pumpAndSettle();

      expect(find.text('Klausur Netztechnik'), findsOneWidget);
      expect(find.text('Kept "Klausur Netztechnik" (renamed)'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(find.text('Klausur Netztechnik'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      stack.viewModel.dispose();
    },
  );

  testWidgets(
    'uncertain rename shows M3 Standard Bottom Sheet and Show/collapse work',
    (tester) async {
      final stack = await buildStack({'Software Engineering'});
      stack.remote.entries = [
        _entry('Software Engineering', ScheduleEntryType.Class),
      ];
      await stack.provider.getUpdatedSchedule(
        DateTime(2026, 12, 7),
        DateTime(2026, 12, 14),
        CancellationToken(),
      );
      await stack.viewModel.initialize();

      await tester.pumpWidget(
        wrapApp(
          child: ChangeNotifierProvider<WeeklyScheduleViewModel>.value(
            value: stack.viewModel,
            child: const WeeklySchedulePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      stack.remote.entries = [
        _entry('SWE Projektblock', ScheduleEntryType.Class),
      ];
      await stack.viewModel.refreshVisibleWeek();
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('timetable_rename_review_sheet')),
        findsOneWidget,
      );
      expect(find.text('Possible renamed event'), findsOneWidget);
      expect(find.text('SWE Projektblock'), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey<String>('timetable_rename_drag_handle')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Show'), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey<String>('timetable_rename_drag_handle')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Show'), findsOneWidget);

      await tester.tap(find.text('Show'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('timetable_rename_review_sheet')),
        findsNothing,
      );
      expect(find.text('SWE Projektblock'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      stack.viewModel.dispose();
    },
  );

  for (final scenario in [
    (name: 'phone portrait', size: const Size(390, 844), wide: false),
    (name: 'foldable cover', size: const Size(360, 780), wide: false),
    (name: 'foldable unfolded', size: const Size(673, 841), wide: true),
    (name: 'tablet landscape', size: const Size(1024, 768), wide: true),
    (name: 'compact landscape', size: const Size(780, 360), wide: true),
  ]) {
    testWidgets(
      'TimetableRenameReviewSheet adapts cleanly on ${scenario.name} (de & en)',
      (tester) async {
        tester.view.physicalSize = scenario.size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final renames = [
          PendingTimetableRename(
            sourceIdentity: sourceId,
            oldTitle: 'Klausur Netztechnik  KA-TINF25B6',
            newTitle: 'Prüfung NT',
            candidateStart: DateTime(2026, 12, 9, 9),
            candidateEnd: DateTime(2026, 12, 9, 11),
            createdAt: weekAnchor,
          ),
          PendingTimetableRename(
            sourceIdentity: sourceId,
            oldTitle: 'Verteilte Systeme',
            newTitle: 'Distributed Systems Lab',
            candidateStart: DateTime(2026, 12, 10, 14),
            candidateEnd: DateTime(2026, 12, 10, 16),
            createdAt: weekAnchor,
          ),
        ];

        for (final (locale, theme) in [
          (const Locale('en'), AppTheme.Dark),
          (const Locale('de'), AppTheme.Light),
        ]) {
          await tester.pumpWidget(
            wrapApp(
              locale: locale,
              theme: theme,
              child: Column(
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
            ),
          );
          await tester.pumpAndSettle();

          final sheetFinder = find.byKey(
            const ValueKey<String>('timetable_rename_review_sheet'),
          );
          expect(sheetFinder, findsOneWidget);
          final rect = tester.getRect(sheetFinder);
          expect(tester.takeException(), isNull);
          expect(rect.height, lessThan(scenario.size.height * 0.7));

          if (scenario.wide) {
            expect(
              rect.width,
              lessThanOrEqualTo(TimetableRenameReviewSheet.maxWideWidth),
            );
            expect(
              rect.left,
              greaterThanOrEqualTo(
                TimetableRenameReviewSheet.wideHorizontalMargin - 0.5,
              ),
            );
            expect(
              (scenario.size.width - rect.right - rect.left).abs(),
              lessThanOrEqualTo(1.0),
            );
          } else {
            expect(rect.width, closeTo(scenario.size.width, 0.5));
          }
        }
      },
    );
  }

  testWidgets('TimetableRenameReviewSheet avoids straddling a foldable hinge', (
    tester,
  ) async {
    const size = Size(824, 840);
    const hingeRect = Rect.fromLTWH(400, 0, 24, 840);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      wrapApp(
        child: MediaQuery(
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
                renames: [
                  PendingTimetableRename(
                    sourceIdentity: sourceId,
                    oldTitle: 'Software Engineering',
                    newTitle: 'SWE Projektblock',
                    candidateStart: DateTime(2026, 12, 9, 9),
                    candidateEnd: DateTime(2026, 12, 9, 11),
                    createdAt: weekAnchor,
                  ),
                ],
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

    final rect = tester.getRect(
      find.byKey(const ValueKey<String>('timetable_rename_review_sheet')),
    );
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

class _MemoryTimetables implements TimetableRepository {
  List<TimetableConfiguration> sources;
  List<ScheduleEntry> entries = [];
  List<PendingTimetableRename> pending = [];
  final Set<TimetableRenameKey> dismissed = {};
  int revision = 1;

  _MemoryTimetables(this.sources);

  @override
  Future<List<TimetableConfiguration>> load() async => sources;

  @override
  Future<TimetableSnapshot> loadSnapshot() async =>
      TimetableSnapshot(sources, revision);

  @override
  Future<PreviousScheduleWindow> persistSchedule(
    Schedule schedule,
    DateTime start,
    DateTime end,
    int rev,
  ) async {
    final previousEntries = entries
        .where((e) => e.end.isAfter(start) && e.start.isBefore(end))
        .toList();
    final previousSources = List<TimetableConfiguration>.from(sources);
    final reconciliation = ScheduleRenameReconciler().reconcile(
      sources: previousSources,
      previous: Schedule.fromList(previousEntries),
      updated: schedule,
      dismissedKeys: dismissed,
    );
    entries = [
      ...entries.where((e) => !e.end.isAfter(start) || !e.start.isBefore(end)),
      ...schedule.entries,
    ];
    for (final rename in reconciliation.autoApplied) {
      sources = [
        for (final s in sources)
          if (s.id == rename.sourceIdentity)
            s.withModule(rename.newTitle, rename.included)
          else
            s,
      ];
    }
    pending = [...pending, ...reconciliation.uncertain];
    return PreviousScheduleWindow(
      schedule: Schedule.fromList(previousEntries),
      coverage: const [],
      previousSources: previousSources,
      reconciliation: reconciliation,
      pendingRenamesChanged: !reconciliation.isEmpty,
    );
  }

  @override
  Future<List<PendingTimetableRename>> loadPendingRenames() async =>
      List<PendingTimetableRename>.from(pending);

  @override
  Future<void> acceptPendingRename(PendingTimetableRename rename) async {
    sources = [
      for (final s in sources)
        if (s.id == rename.sourceIdentity)
          s.withModule(rename.newTitle, true)
        else
          s,
    ];
    pending.removeWhere(
      (p) =>
          p.sourceIdentity == rename.sourceIdentity &&
          (p.oldTitle == rename.oldTitle || p.newTitle == rename.newTitle),
    );
    revision++;
  }

  @override
  Future<void> dismissPendingRename(PendingTimetableRename rename) async {
    dismissed.add(rename.key);
    pending.removeWhere((p) => p.key == rename.key);
  }

  @override
  Future<void> revertAutoKeptRenames(
    List<AutoAppliedTimetableRename> renames,
  ) async {
    for (final r in renames) {
      dismissed.add(r.key);
      sources = [
        for (final s in sources)
          if (s.id == r.sourceIdentity)
            s.withModule(r.newTitle, false).withModule(r.oldTitle, true)
          else
            s,
      ];
    }
    revision++;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _MemoryEntries implements ScheduleEntryRepository {
  final _MemoryTimetables _store;
  _MemoryEntries(this._store);
  @override
  Future<Schedule> queryScheduleBetweenDates(DateTime s, DateTime e) async =>
      Schedule.fromList(
        _store.entries
            .where((x) => x.end.isAfter(s) && x.start.isBefore(e))
            .toList(),
      );
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _MemoryQueries implements ScheduleQueryInformationRepository {
  @override
  Future<List<ScheduleQueryInformation>> getQueryInformationBetweenDates(
    DateTime s,
    DateTime e,
  ) async => const [];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _ScriptedSource implements ScheduleSource {
  List<ScheduleEntry> entries = const [];
  @override
  bool canQuery() => true;
  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? token,
  ]) async => ScheduleQueryResult(Schedule.fromList(entries), const []);
}

class _Prefs implements PreferencesProvider {
  @override
  Future<bool> getPrettifySchedule() async => false;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
