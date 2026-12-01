import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/data/timetable_repository.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/model/timetable_configuration.dart';
import 'package:dualmate/schedule/ui/customization/timetable_customization_page.dart';
import 'package:dualmate/schedule/ui/customization/timetable_customization_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an added timetable with every class unchecked is flagged', () async {
    final model = _Model();
    await model.load();

    expect(model.sourcesWithoutSelectedClasses.map((s) => s.id), ['ical:b6']);

    model.includeAllClasses(model.sources.last);

    expect(model.sourcesWithoutSelectedClasses, isEmpty);
    expect(model.sources.last.includes('Software Engineering'), isTrue);
    expect(model.sources.last.includes('A class added next week'), isTrue);
    expect(model.dirty, isTrue);
  });

  for (final includeAll in [true, false]) {
    testWidgets(
      'saving an empty additional timetable asks first (include all: $includeAll)',
      (tester) async {
        final model = _Model();
        await _open(tester, model);

        await tester.tap(find.byKey(const ValueKey('timetable_save_changes')));
        await tester.pumpAndSettle();

        expect(find.text('No classes selected'), findsOneWidget);
        expect(find.textContaining('TINF25B6'), findsWidgets);
        expect(model.saved, isNull);

        await tester.tap(
          find.text(includeAll ? 'Include all classes' : 'Save anyway'),
        );
        await tester.pumpAndSettle();

        expect(model.saved, isNotNull);
        expect(model.saved!.last.includeAll, includeAll);
        await tester.pumpWidget(const SizedBox());
        model.dispose();
      },
    );
  }

  testWidgets('dismissing the question does not save', (tester) async {
    final model = _Model();
    await _open(tester, model);

    await tester.tap(find.byKey(const ValueKey('timetable_save_changes')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(find.text('No classes selected'), findsNothing);
    expect(model.saved, isNull);
    await tester.pumpWidget(const SizedBox());
    model.dispose();
  });
}

class _Model extends TimetableCustomizationViewModel {
  List<TimetableConfiguration>? saved;

  _Model() : super(repository: _Repository(), sourceProvider: _Sources());

  @override
  Future<void> load() async {
    sources = [
      TimetableConfiguration(
        id: 'rapla:b4',
        label: 'TINF25B4',
        type: ScheduleSourceType.Rapla,
        value: 'https://example.com',
        includeAll: true,
      ),
      TimetableConfiguration(
        id: 'ical:b6',
        label: 'TINF25B6',
        type: ScheduleSourceType.Ical,
        value: 'https://example.com/b6.ics',
      ),
    ];
    modules = {
      for (final source in sources)
        source.id: ['Software Engineering', 'Databases'],
    };
    loading = false;
    notifyListeners();
  }

  @override
  Future<void> save() async {
    saved = List.of(sources);
    dirty = false;
  }
}

Future<void> _open(WidgetTester tester, _Model model) async {
  tester.view.physicalSize = const Size(800, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [LocalizationDelegate()],
      home: TimetableCustomizationPage(viewModel: model),
    ),
  );
  await tester.pumpAndSettle();
}

class _Repository implements TimetableRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sources implements ScheduleSourceProvider {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
