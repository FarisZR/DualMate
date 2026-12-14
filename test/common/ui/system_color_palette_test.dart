import 'package:dualmate/common/data/preferences/app_theme_enum.dart';
import 'package:dualmate/common/ui/colors.dart';
import 'package:dualmate/common/ui/system_color_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

Map<String, Object> palettes({bool gray = false}) {
  List<int> tones(double hue, double chroma) => [
    for (final tone in TonalPalette.commonTones)
      Hct.from(hue, gray ? 0 : chroma, tone.toDouble()).toInt().toSigned(32),
  ];
  return {
    'primary': tones(140, 40),
    'secondary': tones(140, 16),
    'tertiary': tones(200, 24),
    'neutral': tones(140, 4),
    'neutralVariant': tones(140, 8),
  };
}

void main() {
  test('missing or incomplete palettes keep the red fallback', () {
    expect(systemColorSchemes(null), isNull);
    expect(systemColorSchemes(palettes()..remove('neutral')), isNull);
    expect(systemColorSchemes(palettes()..['primary'] = [0]), isNull);
    expect(
      ColorPalettes.buildTheme(AppTheme.Dark).colorScheme.primary,
      ColorScheme.fromSeed(
        seedColor: ColorPalettes.main,
        brightness: Brightness.dark,
      ).primary,
    );
  });

  test('monochrome stays neutral through both app themes', () {
    final colors = systemColorSchemes(palettes(gray: true))!;
    for (final mode in [AppTheme.Light, AppTheme.Dark]) {
      final c = ColorPalettes.buildTheme(
        mode,
        systemColors: colors,
      ).colorScheme;
      expect(c, mode == AppTheme.Light ? colors.light : colors.dark);
      for (final color in [
        c.primary,
        c.secondary,
        c.tertiary,
        c.surface,
        c.surfaceContainerLowest,
        c.surfaceContainerLow,
        c.surfaceContainer,
        c.surfaceContainerHigh,
        c.surfaceContainerHighest,
        c.inversePrimary,
        c.outline,
      ]) {
        expect(color.r, closeTo(color.g, 3 / 255));
        expect(color.b, closeTo(color.g, 3 / 255));
      }
    }
  });

  test('Android 12–13 uses the supplied tones for each accent', () {
    final raw = palettes();
    final colors = systemColorSchemes(raw)!;
    Color tone(String key, int t) =>
        Color((raw[key] as List<int>)[TonalPalette.commonTones.indexOf(t)]);
    expect(colors.light.primary, tone('primary', 40));
    expect(colors.light.secondary, tone('secondary', 40));
    expect(colors.dark.tertiary, tone('tertiary', 80));
    expect(colors.dark.primaryContainer, tone('primary', 30));
    expect(colors.light.inversePrimary, tone('primary', 80));
  });

  test(
    'Android 14 roles win and only effective changes invalidate the theme',
    () {
      final raw = palettes()
        ..['light'] = {'primary': 0xff010203, 'primary_fixed': 0xffabcdef}
        ..['dark'] = {
          'primary': -1,
          'surface_container': 0xff191919,
          'on_surface_variant': 0xffcccccc,
        };
      final colors = systemColorSchemes(raw)!;
      expect(colors.light.primary, const Color(0xff010203));
      expect(colors.light.primaryFixed, const Color(0xffabcdef));
      expect(colors.dark.primary, Colors.white);
      expect(colors.dark.surfaceTint, Colors.white);
      expect(colors.dark.surfaceContainer, const Color(0xff191919));
      expect(colors.dark.onSurfaceVariant, const Color(0xffcccccc));
      (raw['dark'] as Map)['future_role'] = 1;
      expect(systemColorSchemes(raw), colors);
      (raw['dark'] as Map)['primary'] = 0xffeeeeee;
      expect(systemColorSchemes(raw), isNot(colors));
    },
  );
}
