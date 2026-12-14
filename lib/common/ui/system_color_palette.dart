import 'package:flutter/material.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

typedef SystemColorSchemes = ({ColorScheme light, ColorScheme dark});

/// Decode Android's five palettes once for both brightnesses.
SystemColorSchemes? systemColorSchemes(Object? raw) {
  if (raw is! Map) return null;
  final palettes = <String, TonalPalette>{};
  for (final name in const [
    'primary',
    'secondary',
    'tertiary',
    'neutral',
    'neutralVariant',
  ]) {
    final tones = raw[name];
    if (tones is! List ||
        tones.length != TonalPalette.commonSize ||
        tones.any((tone) => tone is! int)) {
      return null;
    }
    palettes[name] = TonalPalette.fromList(
      tones.cast<int>().map((argb) => argb.toUnsigned(32)).toList(),
    );
  }

  ColorScheme build(Brightness brightness) {
    final scheme = DynamicScheme(
      sourceColorHct: palettes['primary']!.keyColor,
      variant: Variant.tonalSpot,
      isDark: brightness == Brightness.dark,
      primaryPalette: palettes['primary']!,
      secondaryPalette: palettes['secondary']!,
      tertiaryPalette: palettes['tertiary']!,
      neutralPalette: palettes['neutral']!,
      neutralVariantPalette: palettes['neutralVariant']!,
    );
    // Android 14+ keys match Material's snake_case role names. Resolve
    // missing roles from the supplied palettes, including on Android 12–13.
    final roles = raw[brightness.name];
    Color role(DynamicColor color) {
      final value = roles is Map ? roles[color.name] : null;
      return Color(value is int ? value : color.getArgb(scheme));
    }

    final primary = role(MaterialDynamicColors.primary);
    return ColorScheme(
      brightness: brightness,
      primary: primary,
      onPrimary: role(MaterialDynamicColors.onPrimary),
      primaryContainer: role(MaterialDynamicColors.primaryContainer),
      onPrimaryContainer: role(MaterialDynamicColors.onPrimaryContainer),
      primaryFixed: role(MaterialDynamicColors.primaryFixed),
      primaryFixedDim: role(MaterialDynamicColors.primaryFixedDim),
      onPrimaryFixed: role(MaterialDynamicColors.onPrimaryFixed),
      onPrimaryFixedVariant: role(MaterialDynamicColors.onPrimaryFixedVariant),
      secondary: role(MaterialDynamicColors.secondary),
      onSecondary: role(MaterialDynamicColors.onSecondary),
      secondaryContainer: role(MaterialDynamicColors.secondaryContainer),
      onSecondaryContainer: role(MaterialDynamicColors.onSecondaryContainer),
      secondaryFixed: role(MaterialDynamicColors.secondaryFixed),
      secondaryFixedDim: role(MaterialDynamicColors.secondaryFixedDim),
      onSecondaryFixed: role(MaterialDynamicColors.onSecondaryFixed),
      onSecondaryFixedVariant: role(
        MaterialDynamicColors.onSecondaryFixedVariant,
      ),
      tertiary: role(MaterialDynamicColors.tertiary),
      onTertiary: role(MaterialDynamicColors.onTertiary),
      tertiaryContainer: role(MaterialDynamicColors.tertiaryContainer),
      onTertiaryContainer: role(MaterialDynamicColors.onTertiaryContainer),
      tertiaryFixed: role(MaterialDynamicColors.tertiaryFixed),
      tertiaryFixedDim: role(MaterialDynamicColors.tertiaryFixedDim),
      onTertiaryFixed: role(MaterialDynamicColors.onTertiaryFixed),
      onTertiaryFixedVariant: role(
        MaterialDynamicColors.onTertiaryFixedVariant,
      ),
      error: role(MaterialDynamicColors.error),
      onError: role(MaterialDynamicColors.onError),
      errorContainer: role(MaterialDynamicColors.errorContainer),
      onErrorContainer: role(MaterialDynamicColors.onErrorContainer),
      surface: role(MaterialDynamicColors.surface),
      onSurface: role(MaterialDynamicColors.onSurface),
      onSurfaceVariant: role(MaterialDynamicColors.onSurfaceVariant),
      surfaceDim: role(MaterialDynamicColors.surfaceDim),
      surfaceBright: role(MaterialDynamicColors.surfaceBright),
      surfaceContainerLowest: role(
        MaterialDynamicColors.surfaceContainerLowest,
      ),
      surfaceContainerLow: role(MaterialDynamicColors.surfaceContainerLow),
      surfaceContainer: role(MaterialDynamicColors.surfaceContainer),
      surfaceContainerHigh: role(MaterialDynamicColors.surfaceContainerHigh),
      surfaceContainerHighest: role(
        MaterialDynamicColors.surfaceContainerHighest,
      ),
      outline: role(MaterialDynamicColors.outline),
      outlineVariant: role(MaterialDynamicColors.outlineVariant),
      inverseSurface: role(MaterialDynamicColors.inverseSurface),
      onInverseSurface: role(MaterialDynamicColors.inverseOnSurface),
      inversePrimary: role(MaterialDynamicColors.inversePrimary),
      shadow: role(MaterialDynamicColors.shadow),
      scrim: role(MaterialDynamicColors.scrim),
      surfaceTint: primary,
    );
  }

  return (light: build(Brightness.light), dark: build(Brightness.dark));
}
