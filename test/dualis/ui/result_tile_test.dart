import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/dualis/model/exam.dart';
import 'package:dualmate/dualis/ui/widgets/result_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('failed stands out from passed on a red phone theme', (
    tester,
  ) async {
    Future<double> pill(ExamState state) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(colorSchemeSeed: const Color(0xFFB3261E)),
          localizationsDelegates: const [LocalizationDelegate()],
          home: ResultTile(
            title: 'Exam',
            subtitle: '',
            grade: '1,7',
            state: state,
            first: true,
            last: true,
          ),
        ),
      );
      final box = tester.widget<DecoratedBox>(find.byType(DecoratedBox).last);
      return (box.decoration as BoxDecoration).color!.computeLuminance() + .05;
    }

    final passed = await pill(ExamState.Passed);
    expect(passed / await pill(ExamState.Failed), greaterThan(3));
  });
}
