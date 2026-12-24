import 'dart:async';

import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/dualis/model/exam.dart';
import 'package:dualmate/dualis/model/exam_grade.dart';
import 'package:dualmate/dualis/model/module.dart';
import 'package:dualmate/dualis/model/semester.dart';
import 'package:dualmate/dualis/model/study_grades.dart';
import 'package:dualmate/dualis/service/dualis_service.dart';
import 'package:dualmate/dualis/ui/exam_results_page/exam_results_page.dart';
import 'package:dualmate/dualis/ui/study_overview/study_overview_page.dart';
import 'package:dualmate/dualis/ui/viewmodels/study_grades_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../schedule/schedule_test_data.dart';

import 'package:property_change_notifier/property_change_notifier.dart';
import 'package:provider/provider.dart';

import '../../support/in_memory_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'module names, grades and status stay readable with large type on phones',
    (tester) async {
      tester.view.physicalSize = const Size(320, 760);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      const name = 'Mathematische Grundlagen der Wirtschaftsinformatik';
      final model = _buildViewModel(
        _ImmediateDualisService(
          modules: [
            Module([], 'M1', name, '5', '1,3', ExamState.Passed),
            Module([], 'M2', 'Algorithms', '6', '5,0', ExamState.Failed),
          ],
        ),
      );
      addTearDown(model.dispose);
      await model.loadAllModules();
      await tester.pumpWidget(_wrapOverview(model));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.widget<Text>(find.text(name)).maxLines, isNull);
      expect(find.text('1,3'), findsOneWidget);
      expect(find.byTooltip('Passed'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('5,0'), 200);
      expect(find.byTooltip('Not passed'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    },
  );

  testWidgets('results do not blink when a refresh finishes', (tester) async {
    Module module() => Module(
      [Exam('Klausur', ExamGrade.graded('1,7'), 'SoSe 2026')],
      'M1',
      'Datenbanken',
      '5',
      '1,7',
      ExamState.Passed,
    );
    double opacity() => tester
        .widget<SliverFadeTransition>(find.byType(SliverFadeTransition))
        .opacity
        .value;
    final service = _ImmediateDualisService(
      modules: [module()],
      semester: Semester('SoSe 2026', [module()]),
    );
    final viewModel = _buildViewModel(service);
    addTearDown(viewModel.dispose);
    await viewModel.loadAllModules();
    await viewModel.loadSemester('SoSe 2026');

    await tester.pumpWidget(_wrapOverview(viewModel));
    await tester.pumpAndSettle();
    service.modules = [module()];
    await viewModel.loadAllModules();
    await tester.pump();
    expect(opacity(), 1);

    await tester.pumpWidget(_wrapExamResults(viewModel));
    await tester.pumpAndSettle();
    service.semester = Semester('SoSe 2026', [module()]);
    await viewModel.loadSemester('SoSe 2026', force: true);
    await tester.pump();
    expect(opacity(), 1);
  });

  testWidgets('overview module rows are built lazily', (tester) async {
    final viewModel = _buildViewModel(
      _ImmediateDualisService(
        modules: List<Module>.generate(
          100,
          (index) => Module(
            const <Exam>[],
            'module-$index',
            'Module $index',
            '5',
            '1.3',
            ExamState.Passed,
          ),
        ),
      ),
    );
    addTearDown(viewModel.dispose);

    await viewModel.loadAllModules();
    await tester.pumpWidget(_wrapOverview(viewModel));
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('dualis_overview_module_row_0')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('dualis_overview_module_row_99')),
      findsNothing,
    );
    expect(find.byType(DataTable), findsNothing);
  });

  testWidgets('exam rows keep long labels safe without eager DataTable rows', (
    tester,
  ) async {
    const longExamName =
        'Kombinierte Pruefung mit Klausur und sehr langem Modulnamen';
    final viewModel = _buildViewModel(
      _ImmediateDualisService(
        semester: Semester('SoSe 2026', [
          Module(
            List<Exam>.generate(
              100,
              (index) => Exam(
                index == 0 ? longExamName : 'Exam $index',
                ExamGrade.graded('1,7'),
                'SoSe 2026',
              ),
            ),
            'module-1',
            'Schluesselqualifikationen',
            '5,0',
            '1,7',
            ExamState.Passed,
          ),
        ]),
      ),
    );
    addTearDown(viewModel.dispose);

    await viewModel.loadSemester('SoSe 2026');
    await tester.pumpWidget(_wrapExamResults(viewModel));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text(longExamName), findsOneWidget);
    expect(tester.widget<Text>(find.text(longExamName)).maxLines, isNull);
    expect(find.byType(DropdownButton<String>), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('dualis_exam_row_0_0')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('dualis_exam_row_0_99')),
      findsNothing,
    );
    expect(find.byType(DataTable), findsNothing);
  });

  testWidgets(
    'semester menu refreshes choices even when selection is unchanged',
    (tester) async {
      final service = _ImmediateDualisService();
      final model = _buildViewModel(service);
      addTearDown(model.dispose);
      await model.loadSemester('WS 2026');
      await tester.pumpWidget(_wrapExamResults(model));
      await tester.pumpAndSettle();
      service.semesterNames = ['WS 2026', 'SoSe 2026'];
      await model.loadSemesterNames();
      await tester.pumpAndSettle();
      await tester.tap(find.text('WS 2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('SoSe 2026'));
      await tester.pumpAndSettle();
      expect(model.currentSemesterName, 'SoSe 2026');
    },
  );

  testWidgets('exam status uses each recorded grade across module boundaries', (
    tester,
  ) async {
    final model = _buildViewModel(
      _ImmediateDualisService(
        semester: Semester('WS', [
          Module(
            [Exam('Project', ExamGrade.passed(), 'WS')],
            'a',
            'Systems',
            '5',
            '',
            ExamState.Passed,
          ),
          Module(
            [
              Exam('Lab', ExamGrade.failed(), 'WS'),
              Exam('Report', ExamGrade.notGraded(), 'WS'),
            ],
            'b',
            'Architecture',
            '6',
            '',
            ExamState.Pending,
          ),
        ]),
      ),
    );
    addTearDown(model.dispose);
    await model.loadSemester('WS');
    await tester.pumpWidget(_wrapExamResults(model));
    await tester.pumpAndSettle();
    for (final (row, label) in [
      ('0_0', 'Passed'),
      ('1_0', 'Not passed'),
      ('1_1', 'Pending'),
    ]) {
      expect(
        find.descendant(
          of: find.byKey(ValueKey('dualis_exam_row_$row')),
          matching: find.text(label),
        ),
        findsOneWidget,
      );
    }
  });

  testWidgets('semester loading transitions to lazy exam content', (
    tester,
  ) async {
    final service = _BlockingSemesterService();
    final viewModel = _buildViewModel(service);
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_wrapExamResults(viewModel));
    unawaited(viewModel.loadSemester('WS 2026'));
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('dualis_semester_loading')),
      findsOneWidget,
    );

    service.complete(
      Semester('WS 2026', [
        Module(
          const <Exam>[],
          'module-2',
          'Databases',
          '5',
          '2.0',
          ExamState.Passed,
        ),
      ]),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('dualis_semester_loading')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('dualis_exam_module_header_0')),
      findsOneWidget,
    );
  });
}

StudyGradesViewModel _buildViewModel(DualisService service) {
  final preferences = PreferencesProvider(
    InMemoryPreferencesAccess(),
    InMemorySecureStorageAccess(),
  );
  return StudyGradesViewModel(
    preferences,
    service,
    ScheduleSourceProvider(preferences, true, TestTimetables()),
  );
}

Widget _wrapOverview(StudyGradesViewModel viewModel) {
  return _wrapPage(viewModel, StudyOverviewPage());
}

Widget _wrapExamResults(StudyGradesViewModel viewModel) {
  return _wrapPage(viewModel, ExamResultsPage());
}

Widget _wrapPage(StudyGradesViewModel viewModel, Widget page) {
  return ChangeNotifierProvider<StudyGradesViewModel>.value(
    value: viewModel,
    child: MaterialApp(
      localizationsDelegates: const [
        LocalizationDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('en'), Locale('de')],
      home: Scaffold(
        body: PropertyChangeProvider<StudyGradesViewModel, String>(
          value: viewModel,
          child: page,
        ),
      ),
    ),
  );
}

class _ImmediateDualisService extends DualisService {
  List<Module> modules;
  Semester? semester;
  List<String> semesterNames = [];

  _ImmediateDualisService({this.modules = const [], this.semester});

  @override
  Future<LoginResult> login(
    String username,
    String password, [
    CancellationToken? cancellationToken,
  ]) async => LoginResult.LoggedIn;

  @override
  Future<List<Module>> queryAllModules([
    CancellationToken? cancellationToken,
  ]) async => modules;

  @override
  Future<Semester> querySemester(
    String name, [
    CancellationToken? cancellationToken,
  ]) async => semester ?? Semester(name, const <Module>[]);

  @override
  Future<List<String>> querySemesterNames([
    CancellationToken? cancellationToken,
  ]) async => semesterNames;

  @override
  Future<StudyGrades> queryStudyGrades([
    CancellationToken? cancellationToken,
  ]) async => StudyGrades(0, 0, 0, 0);

  @override
  Future<void> logout([CancellationToken? cancellationToken]) async {}

  @override
  void clearCache() {}
}

class _BlockingSemesterService extends _ImmediateDualisService {
  final Completer<Semester> _semesterCompleter = Completer<Semester>();

  @override
  Future<Semester> querySemester(
    String name, [
    CancellationToken? cancellationToken,
  ]) => _semesterCompleter.future;

  void complete(Semester semester) {
    _semesterCompleter.complete(semester);
  }
}
