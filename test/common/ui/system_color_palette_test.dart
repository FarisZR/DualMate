import 'package:dualmate/common/data/preferences/app_theme_enum.dart';
import 'package:dualmate/common/ui/colors.dart';
import 'package:dualmate/common/ui/system_color_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

/// Tones in [TonalPalette.commonTones] order (0, 10, ..., 99, 100), as Android
/// reports `system_accent1_1000` ... `system_accent1_0`.
List<int> _palette(double hue, double chroma) => [
  for (final tone in TonalPalette.commonTones)
    Hct.from(hue, chroma, tone.toDouble()).toInt(),
];

/// The gray palettes Android produces for the monochrome ("white") style.
Map<String, Object?> _monochromePlatformColors() => {
  'palettes': {
    for (final name in SystemColorPalette.paletteNames)
      name: [
        for (final tone in TonalPalette.commonTones)
          Hct.from(0, 0, tone.toDouble()).toInt() | 0xFF000000,
      ],
  },
};

Map<String, Object?> _colorfulPlatformColors({
  Map<String, int>? light,
  Map<String, int>? dark,
}) => {
  'palettes': {
    'primary': _palette(140, 40),
    'secondary': _palette(140, 16),
    'tertiary': _palette(200, 24),
    'neutral': _palette(140, 4),
    'neutralVariant': _palette(140, 8),
  },
  'light': ?light,
  'dark': ?dark,
};

/// How far apart the red, green and blue channels are; 0 is a pure gray.
int _channelSpread(Color color) {
  final argb = color.toARGB32();
  final channels = [(argb >> 16) & 0xFF, (argb >> 8) & 0xFF, argb & 0xFF];
  return channels.reduce((a, b) => a > b ? a : b) -
      channels.reduce((a, b) => a < b ? a : b);
}

List<(String, Color)> _nonErrorRoles(ColorScheme c) => [
  ('primary', c.primary),
  ('onPrimary', c.onPrimary),
  ('primaryContainer', c.primaryContainer),
  ('onPrimaryContainer', c.onPrimaryContainer),
  ('secondary', c.secondary),
  ('secondaryContainer', c.secondaryContainer),
  ('tertiary', c.tertiary),
  ('tertiaryContainer', c.tertiaryContainer),
  ('surface', c.surface),
  ('onSurface', c.onSurface),
  ('onSurfaceVariant', c.onSurfaceVariant),
  ('surfaceDim', c.surfaceDim),
  ('surfaceBright', c.surfaceBright),
  ('surfaceContainerLowest', c.surfaceContainerLowest),
  ('surfaceContainerLow', c.surfaceContainerLow),
  ('surfaceContainer', c.surfaceContainer),
  ('surfaceContainerHigh', c.surfaceContainerHigh),
  ('surfaceContainerHighest', c.surfaceContainerHighest),
  ('outline', c.outline),
  ('outlineVariant', c.outlineVariant),
  ('inverseSurface', c.inverseSurface),
  ('inversePrimary', c.inversePrimary),
];

void main() {
  group('SystemColorPalette.fromPlatform', () {
    test('parses Android 12+ palettes and Android 14+ roles', () {
      final palette = SystemColorPalette.fromPlatform(
        _colorfulPlatformColors(
          light: {'primary': 0xFF112233},
          dark: {'primary': 0xFF445566},
        ),
      );

      expect(palette, isNotNull);
      expect(palette!.lightRoles, {'primary': 0xFF112233});
      expect(palette.darkRoles, {'primary': 0xFF445566});
    });

    test('rejects missing or malformed palettes', () {
      expect(SystemColorPalette.fromPlatform(null), isNull);
      expect(SystemColorPalette.fromPlatform(<String, Object?>{}), isNull);

      final missingTertiary = _colorfulPlatformColors();
      (missingTertiary['palettes']! as Map).remove('tertiary');
      expect(SystemColorPalette.fromPlatform(missingTertiary), isNull);

      final shortPalette = _colorfulPlatformColors();
      (shortPalette['palettes']! as Map)['primary'] = [0xFF000000];
      expect(SystemColorPalette.fromPlatform(shortPalette), isNull);
    });

    test('ignores unknown role names from newer Android versions', () {
      final palette = SystemColorPalette.fromPlatform(
        _colorfulPlatformColors(
          dark: {'primary': 0xFF445566, 'someFutureRole': 0xFF000000},
        ),
      )!;

      expect(palette.darkRoles, {'primary': 0xFF445566});
    });

    test('compares by value so resume refreshes do not rebuild the app', () {
      final a = SystemColorPalette.fromPlatform(
        _colorfulPlatformColors(dark: {'primary': 0xFF445566}),
      );
      final b = SystemColorPalette.fromPlatform(
        _colorfulPlatformColors(dark: {'primary': 0xFF445566}),
      );
      final c = SystemColorPalette.fromPlatform(
        _colorfulPlatformColors(dark: {'primary': 0xFF000000}),
      );

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(c));
    });
  });

  group('SystemColorPalette.toColorScheme', () {
    for (final brightness in Brightness.values) {
      test('keeps the monochrome system style neutral in $brightness', () {
        final scheme = SystemColorPalette.fromPlatform(
          _monochromePlatformColors(),
        )!.toColorScheme(brightness);

        for (final (name, color) in _nonErrorRoles(scheme)) {
          expect(
            _channelSpread(color),
            lessThanOrEqualTo(3),
            reason: '$name should stay gray, was $color',
          );
        }
      });
    }

    test('maps Android 12 and 13 palette tones to Material 3 roles', () {
      final platform = _colorfulPlatformColors();
      final palette = SystemColorPalette.fromPlatform(platform)!;
      final primaryTones =
          (platform['palettes']! as Map)['primary'] as List<int>;
      int tone(int t) => primaryTones[TonalPalette.commonTones.indexOf(t)];

      final light = palette.toColorScheme(Brightness.light);
      final dark = palette.toColorScheme(Brightness.dark);

      expect(light.primary, Color(tone(40)));
      expect(light.primaryContainer, Color(tone(90)));
      expect(dark.primary, Color(tone(80)));
      expect(dark.primaryContainer, Color(tone(30)));
      expect(light.inversePrimary, Color(tone(80)));
      expect(light.brightness, Brightness.light);
      expect(dark.brightness, Brightness.dark);
    });

    test('uses the exact Android 14+ system roles for each brightness', () {
      final palette = SystemColorPalette.fromPlatform(
        _colorfulPlatformColors(
          light: {
            'primary': 0xFF010203,
            'surface': 0xFFFAFAFA,
            'surfaceContainer': 0xFFEEEEEE,
            'primaryFixed': 0xFF0A0B0C,
          },
          dark: {
            'primary': 0xFFF1F2F3,
            'surface': 0xFF111111,
            'surfaceContainer': 0xFF1F1F1F,
            'onSurfaceVariant': 0xFFC4C4C4,
            'primaryFixed': 0xFF0A0B0C,
          },
        ),
      )!;

      final light = palette.toColorScheme(Brightness.light);
      final dark = palette.toColorScheme(Brightness.dark);

      expect(light.primary, const Color(0xFF010203));
      expect(light.surfaceTint, const Color(0xFF010203));
      expect(light.surface, const Color(0xFFFAFAFA));
      expect(light.surfaceContainer, const Color(0xFFEEEEEE));
      expect(light.primaryFixed, const Color(0xFF0A0B0C));
      expect(dark.primary, const Color(0xFFF1F2F3));
      expect(dark.surfaceTint, const Color(0xFFF1F2F3));
      expect(dark.surface, const Color(0xFF111111));
      expect(dark.surfaceContainer, const Color(0xFF1F1F1F));
      expect(dark.onSurfaceVariant, const Color(0xFFC4C4C4));
    });
  });

  group('ColorPalettes.buildTheme', () {
    test('follows the system palette instead of re-deriving a seed', () {
      final palette = SystemColorPalette.fromPlatform(
        _monochromePlatformColors(),
      )!;

      for (final mode in [AppTheme.Light, AppTheme.Dark]) {
        final theme = ColorPalettes.buildTheme(mode, systemColors: palette);
        final brightness = mode == AppTheme.Dark
            ? Brightness.dark
            : Brightness.light;

        expect(theme.colorScheme, palette.toColorScheme(brightness));
        expect(theme.scaffoldBackgroundColor, theme.colorScheme.surface);
      }
    });

    test('keeps DualMate red when the device has no system palette', () {
      final theme = ColorPalettes.buildTheme(AppTheme.Dark);
      final seeded = ColorScheme.fromSeed(
        seedColor: ColorPalettes.main,
        brightness: Brightness.dark,
      );

      expect(theme.colorScheme.primary, seeded.primary);
      expect(theme.colorScheme.surface, seeded.surface);
    });
  });
}
