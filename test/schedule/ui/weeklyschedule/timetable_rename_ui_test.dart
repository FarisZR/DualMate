import 'dart:ui' as ui;

import 'package:dualmate/common/data/preferences/app_theme_enum.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/colors.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/model/pending_timetable_rename.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:dualmate/schedule/ui/viewmodels/weekly_schedule_view_model.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/timetable_rename_review_sheet.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/weekly_schedule_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../../support/class_title_finder.dart';

void main() {
  const sourceId = 'rapla:b6';
  final weekAnchor = DateTime(2026, 12, 8, 8);
  const sheetKey = ValueKey<String>('timetable_rename_review_sheet');
  const handleKey = ValueKey<String>('timetable_rename_drag_handle');

  PendingTimetableRename candidate(
    String oldTitle,
    String newTitle,
    DateTime start,
  ) => PendingTimetableRename(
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

  Future<({WeeklyScheduleViewModel vm, _FakeRenameProvider provider})>
  mountPage(WidgetTester tester, ScheduleEntry initial) async {
    final provider = _FakeRenameProvider([initial]);
    final sources = _FakeSources();
    final vm = WeeklyScheduleViewModel(
      provider,
      sources,
      nowProvider: () => weekAnchor,
    );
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
    return (vm: vm, provider: provider);
  }

  testWidgets(
    'auto-kept rename shows floating SnackBar with Undo that reverts selection',
    (tester) async {
      final s = await mountPage(
        tester,
        _entry('Klausur Netztechnik  KA-TINF25B6', ScheduleEntryType.Exam),
      );
      expect(
        findClassTitle('Klausur Netztechnik  KA-TINF25B6'),
        findsOneWidget,
      );

      s.provider.entries = [
        _entry('Klausur Netztechnik', ScheduleEntryType.Exam),
      ];
      s.provider.emit([
        const AutoAppliedTimetableRename(
          sourceIdentity: sourceId,
          oldTitle: 'Klausur Netztechnik  KA-TINF25B6',
          newTitle: 'Klausur Netztechnik',
          included: true,
        ),
      ]);
      await s.vm.refreshVisibleWeek();
      await tester.pumpAndSettle();

      expect(findClassTitle('Klausur Netztechnik'), findsOneWidget);
      expect(find.text('Kept "Klausur Netztechnik" (renamed)'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(s.provider.reverted, hasLength(1));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      s.vm.dispose();
    },
  );

  testWidgets(
    'uncertain rename shows M3 Standard Bottom Sheet and collapse/Show work',
    (tester) async {
      final s = await mountPage(
        tester,
        _entry('Software Engineering', ScheduleEntryType.Class),
      );
      s.provider.pending = [
        candidate(
          'Software Engineering',
          'SWE Projektblock',
          DateTime(2026, 12, 8, 9),
        ),
      ];
      s.provider.emit();
      await tester.pumpAndSettle();

      expect(find.byKey(sheetKey), findsOneWidget);
      expect(find.text('Possible renamed event'), findsOneWidget);

      await tester.tap(find.byKey(handleKey));
      await tester.pumpAndSettle();
      expect(find.text('Show'), findsNothing);

      await tester.tap(find.byKey(handleKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show'));
      await tester.pumpAndSettle();

      expect(s.provider.accepted.single.newTitle, 'SWE Projektblock');
      expect(find.byKey(sheetKey), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      s.vm.dispose();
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
        addTearDown(tester.view.reset);

        final renames = [
          candidate(
            'Klausur Netztechnik  KA-TINF25B6',
            'Prüfung NT',
            DateTime(2026, 12, 9, 9),
          ),
          candidate(
            'Verteilte Systeme',
            'Distributed Systems Lab',
            DateTime(2026, 12, 10, 14),
          ),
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
                renames: [
                  candidate(
                    'Software Engineering',
                    'SWE Projektblock',
                    DateTime(2026, 12, 9, 9),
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

class _FakeRenameProvider extends Fake implements ScheduleProvider {
  List<ScheduleEntry> entries;
  List<PendingTimetableRename> pending = [];
  final List<PendingTimetableRename> accepted = [];
  final List<AutoAppliedTimetableRename> reverted = [];
  final List<ScheduleRenamesCallback> _callbacks = [];

  _FakeRenameProvider(this.entries);

  void emit([List<AutoAppliedTimetableRename> autoKept = const []]) {
    for (final cb in List.of(_callbacks)) {
      cb(autoKept);
    }
  }

  @override
  Future<Schedule> getCachedSchedule(DateTime s, DateTime e) async =>
      Schedule.fromList(entries);
  @override
  Future<DateTime?> getLastQueryTimeForWindow(DateTime s, DateTime e) async =>
      DateTime(2026, 12, 8, 8);
  @override
  Future<ScheduleQueryResult> getUpdatedSchedule(
    DateTime s,
    DateTime e,
    CancellationToken t, {
    ScheduleRefreshOrigin origin = ScheduleRefreshOrigin.userBrowsing,
  }) async => ScheduleQueryResult(Schedule.fromList(entries), const []);
  @override
  void addRenamesCallback(ScheduleRenamesCallback cb) => _callbacks.add(cb);
  @override
  void removeRenamesCallback(ScheduleRenamesCallback cb) =>
      _callbacks.remove(cb);
  @override
  Future<List<PendingTimetableRename>> loadPendingRenames() async =>
      List.of(pending);
  @override
  Future<void> acceptPendingRename(PendingTimetableRename r) async {
    accepted.add(r);
    pending.removeWhere((p) => p.key == r.key);
    emit();
  }

  @override
  Future<void> revertAutoKeptRenames(List<AutoAppliedTimetableRename> r) async {
    reverted.addAll(r);
    emit();
  }
}

class _FakeSources extends Fake implements ScheduleSourceProvider {
  final ScheduleSource _source = _NoopSource();
  @override
  ScheduleSource get currentScheduleSource => _source;
  @override
  bool didSetupCorrectly() => true;
  @override
  void addDidChangeScheduleSourceCallback(OnDidChangeScheduleSource cb) {}
  @override
  void removeDidChangeScheduleSourceCallback(OnDidChangeScheduleSource cb) {}
}

class _NoopSource implements ScheduleSource {
  @override
  bool canQuery() => true;
  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? t,
  ]) async => ScheduleQueryResult(Schedule(), const []);
}
