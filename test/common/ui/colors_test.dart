import 'package:dualmate/common/data/preferences/app_theme_enum.dart';
import 'package:dualmate/common/ui/colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'system accent customizes both modes without changing the timetable canvas',
    () {
      for (final mode in [AppTheme.Light, AppTheme.Dark]) {
        final standard = ColorPalettes.buildTheme(mode);
        final custom = ColorPalettes.buildTheme(
          mode,
          systemAccent: const Color(0xff14629f),
        );
        expect(custom.colorScheme.primary, isNot(standard.colorScheme.primary));
        expect(
          custom.scaffoldBackgroundColor,
          standard.scaffoldBackgroundColor,
        );
        expect(custom.brightness, standard.brightness);
      }
    },
  );

  for (final mode in [AppTheme.Light, AppTheme.Dark]) {
    test('Material surfaces and selected controls are distinct in $mode', () {
      final theme = ColorPalettes.buildTheme(mode);
      final colors = theme.colorScheme;
      expect(colors.surfaceContainer, isNot(colors.surface));
      expect(colors.primaryContainer, isNot(colors.primary));
      for (final (foreground, background) in [
        (colors.primary, colors.surface),
        (colors.onPrimaryContainer, colors.primaryContainer),
        (colors.onSurfaceVariant, colors.surfaceContainer),
      ]) {
        final values = [
          foreground.computeLuminance(),
          background.computeLuminance(),
        ]..sort();
        expect(
          (values.last + .05) / (values.first + .05),
          greaterThanOrEqualTo(4.5),
        );
      }
    });
  }

  testWidgets('uses subdued divider colors throughout light and dark themes', (
    tester,
  ) async {
    final light = ColorPalettes.buildTheme(AppTheme.Light);
    final dark = ColorPalettes.buildTheme(AppTheme.Dark);

    expect(light.dividerColor, const Color(0xFFD8D8D8));
    expect(light.dividerTheme.color, const Color(0xFFD8D8D8));
    expect(dark.dividerColor, const Color(0xFF3A3A3A));
    expect(dark.dividerTheme.color, const Color(0xFF3A3A3A));

    late BorderSide resolvedBorder;
    await tester.pumpWidget(
      MaterialApp(
        theme: dark,
        home: Builder(
          builder: (context) {
            resolvedBorder = Divider.createBorderSide(context);
            return const Scaffold(body: Divider());
          },
        ),
      ),
    );

    expect(resolvedBorder.color, const Color(0xFF3A3A3A));
  });
}
