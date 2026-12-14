import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/widgets/schedule_entry_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const longTitle =
      'Intercultural Communication Group 2 with long additional details';

  testWidgets('both sides of an ongoing event keep readable titles', (
    tester,
  ) async {
    for (final brightness in Brightness.values) {
      for (final type in ScheduleEntryType.values) {
        await tester.pumpWidget(
          _buildEntryHost(
            width: 70,
            height: 100,
            title: type.name,
            type: type,
            brightness: brightness,
            elapsedFraction: 0.5,
          ),
        );
        await tester.pumpAndSettle();
        final ink = tester.widget<Ink>(find.byType(Ink));
        final decoration = ink.decoration! as BoxDecoration;
        final fills = decoration.gradient!.colors;
        final title = tester.widget<Text>(find.text(type.name));
        final foreground = title.style!.color!.computeLuminance();
        for (final fill in fills) {
          final background = fill.computeLuminance();
          final contrast = foreground > background
              ? (foreground + 0.05) / (background + 0.05)
              : (background + 0.05) / (foreground + 0.05);
          expect(
            contrast,
            greaterThanOrEqualTo(4.5),
            reason: '$type, $brightness',
          );
        }
      }
    }
  });

  testWidgets('compact cards use readable text and tighter padding', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildEntryHost(width: 62, height: 120, title: longTitle),
    );

    final textWidget = tester.widget<Text>(find.text(longTitle));
    expect(textWidget.overflow, TextOverflow.clip);
    expect(textWidget.maxLines ?? 0, greaterThanOrEqualTo(6));
    expect((textWidget.style?.fontSize ?? 0), greaterThanOrEqualTo(13.5));

    final padding = tester.widget<Padding>(
      find.descendant(of: find.byType(InkWell), matching: find.byType(Padding)),
    );
    final insets = padding.padding as EdgeInsets;
    expect(insets.left, 1.35);
    expect(insets.top, 1.2);
  });

  testWidgets('overlapping classes wrap the original course name', (
    tester,
  ) async {
    const title = 'Formale Sprachen';
    await tester.pumpWidget(
      _buildEntryHost(width: 30, height: 110, title: title),
    );
    final label = tester.widget<Text>(find.text(title));
    expect(label.softWrap, isTrue);
    expect(label.maxLines, greaterThan(1));
    expect(find.text('FS'), findsNothing);
  });

  testWidgets('wider cards keep standard overflow strategy', (tester) async {
    await tester.pumpWidget(
      _buildEntryHost(width: 140, height: 160, title: longTitle),
    );

    final textWidget = tester.widget<Text>(find.text(longTitle));
    expect(textWidget.overflow, TextOverflow.ellipsis);
    expect(textWidget.maxLines, greaterThan(3));
    expect((textWidget.style?.fontSize ?? 0), greaterThanOrEqualTo(14.0));
  });
}

Widget _buildEntryHost({
  required double width,
  required double height,
  required String title,
  ScheduleEntryType type = ScheduleEntryType.Class,
  Brightness brightness = Brightness.light,
  double elapsedFraction = 0,
}) {
  final entry = ScheduleEntry(
    start: DateTime(2026, 2, 10, 9),
    end: DateTime(2026, 2, 10, 10),
    title: title,
    details: 'Details',
    professor: 'Professor',
    room: 'R1',
    type: type,
  );

  return MaterialApp(
    theme: ThemeData(brightness: brightness),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: width,
          height: height,
          child: ScheduleEntryWidget(
            scheduleEntry: entry,
            elapsedFraction: elapsedFraction,
            onScheduleEntryTap: (_) {},
          ),
        ),
      ),
    ),
  );
}
