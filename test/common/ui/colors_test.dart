import 'package:dualmate/common/data/preferences/app_theme_enum.dart';
import 'package:dualmate/common/ui/colors.dart';
import 'package:dualmate/common/ui/system_color_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

void main() {
  test(
    'system colors customize both modes with harmonized Material 3 surfaces',
    () {
      final systemColors = SystemColorPalette.fromPlatform({
        'palettes': {
          for (final name in SystemColorPalette.paletteNames)
            name: [
              for (final tone in TonalPalette.commonTones)
                Hct.from(250, 36, tone.toDouble()).toInt(),
            ],
        },
      });
      for (final mode in [AppTheme.Light, AppTheme.Dark]) {
        final standard = ColorPalettes.buildTheme(mode);
        final custom = ColorPalettes.buildTheme(
          mode,
          systemColors: systemColors,
        );
        expect(custom.colorScheme.primary, isNot(standard.colorScheme.primary));
        expect(custom.scaffoldBackgroundColor, custom.colorScheme.surface);
        expect(custom.brightness, standard.brightness);
        expect(custom.appBarTheme.backgroundColor, isNull);
        expect(custom.appBarTheme.scrolledUnderElevation, isNull);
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

    expect(light.dividerColor, light.colorScheme.outlineVariant);
    expect(light.dividerTheme.color, light.colorScheme.outlineVariant);
    expect(dark.dividerColor, dark.colorScheme.outlineVariant);
    expect(dark.dividerTheme.color, dark.colorScheme.outlineVariant);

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

    expect(resolvedBorder.color, dark.colorScheme.outlineVariant);
  });
}
