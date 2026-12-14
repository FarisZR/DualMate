import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

/// The color palette the Android system generated from the user's wallpaper
/// and "Wallpaper & style" choice, as reported by `MainActivity`.
///
/// DualMate uses these colors as they are instead of deriving a new scheme
/// from one accent, so styles such as monochrome stay gray:
/// - Android 14 and newer report the finished Material 3 color roles for
///   light and dark mode ([lightRoles], [darkRoles]). They already include the
///   system style and contrast setting.
/// - Android 12 and 13 only report the five tonal palettes. Material 3 roles
///   are mapped from their tones with the standard Material 3 role tones.
@immutable
class SystemColorPalette {
  SystemColorPalette._({
    required Map<String, List<int>> palettes,
    required this.lightRoles,
    required this.darkRoles,
  }) : _palettes = palettes;

  /// The tonal palettes Android exposes as `system_accent1..3` and
  /// `system_neutral1..2`.
  static const paletteNames = <String>[
    'primary',
    'secondary',
    'tertiary',
    'neutral',
    'neutralVariant',
  ];

  /// Parses the `getSystemColors` result. Returns `null` when the device does
  /// not supply complete palettes, so the caller keeps the DualMate palette.
  static SystemColorPalette? fromPlatform(Object? raw) {
    if (raw is! Map) return null;
    final rawPalettes = raw['palettes'];
    if (rawPalettes is! Map) return null;

    final palettes = <String, List<int>>{};
    for (final name in paletteNames) {
      final tones = rawPalettes[name];
      if (tones is! List ||
          tones.length != TonalPalette.commonSize ||
          tones.any((tone) => tone is! int)) {
        return null;
      }
      palettes[name] = List<int>.unmodifiable(
        tones.cast<int>().map(_unsignedArgb),
      );
    }

    return SystemColorPalette._(
      palettes: palettes,
      lightRoles: _parseRoles(raw['light']),
      darkRoles: _parseRoles(raw['dark']),
    );
  }

  final Map<String, List<int>> _palettes;

  /// Android 14+ light mode roles, keyed by [ColorScheme] field name.
  final Map<String, int> lightRoles;

  /// Android 14+ dark mode roles, keyed by [ColorScheme] field name.
  final Map<String, int> darkRoles;

  late final ColorScheme _light = _buildScheme(Brightness.light);
  late final ColorScheme _dark = _buildScheme(Brightness.dark);

  ColorScheme toColorScheme(Brightness brightness) =>
      brightness == Brightness.dark ? _dark : _light;

  ColorScheme _buildScheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final primary = TonalPalette.fromList(_palettes['primary']!);
    final scheme = DynamicScheme(
      sourceColorHct: primary.keyColor,
      variant: Variant.tonalSpot,
      isDark: isDark,
      primaryPalette: primary,
      secondaryPalette: TonalPalette.fromList(_palettes['secondary']!),
      tertiaryPalette: TonalPalette.fromList(_palettes['tertiary']!),
      neutralPalette: TonalPalette.fromList(_palettes['neutral']!),
      neutralVariantPalette: TonalPalette.fromList(
        _palettes['neutralVariant']!,
      ),
    );
    final roles = isDark ? darkRoles : lightRoles;
    Color role(String name, DynamicColor fallback) =>
        Color(roles[name] ?? fallback.getArgb(scheme));

    final primaryColor = role('primary', MaterialDynamicColors.primary);
    return ColorScheme(
      brightness: brightness,
      primary: primaryColor,
      onPrimary: role('onPrimary', MaterialDynamicColors.onPrimary),
      primaryContainer: role(
        'primaryContainer',
        MaterialDynamicColors.primaryContainer,
      ),
      onPrimaryContainer: role(
        'onPrimaryContainer',
        MaterialDynamicColors.onPrimaryContainer,
      ),
      primaryFixed: role('primaryFixed', MaterialDynamicColors.primaryFixed),
      primaryFixedDim: role(
        'primaryFixedDim',
        MaterialDynamicColors.primaryFixedDim,
      ),
      onPrimaryFixed: role(
        'onPrimaryFixed',
        MaterialDynamicColors.onPrimaryFixed,
      ),
      onPrimaryFixedVariant: role(
        'onPrimaryFixedVariant',
        MaterialDynamicColors.onPrimaryFixedVariant,
      ),
      secondary: role('secondary', MaterialDynamicColors.secondary),
      onSecondary: role('onSecondary', MaterialDynamicColors.onSecondary),
      secondaryContainer: role(
        'secondaryContainer',
        MaterialDynamicColors.secondaryContainer,
      ),
      onSecondaryContainer: role(
        'onSecondaryContainer',
        MaterialDynamicColors.onSecondaryContainer,
      ),
      secondaryFixed: role(
        'secondaryFixed',
        MaterialDynamicColors.secondaryFixed,
      ),
      secondaryFixedDim: role(
        'secondaryFixedDim',
        MaterialDynamicColors.secondaryFixedDim,
      ),
      onSecondaryFixed: role(
        'onSecondaryFixed',
        MaterialDynamicColors.onSecondaryFixed,
      ),
      onSecondaryFixedVariant: role(
        'onSecondaryFixedVariant',
        MaterialDynamicColors.onSecondaryFixedVariant,
      ),
      tertiary: role('tertiary', MaterialDynamicColors.tertiary),
      onTertiary: role('onTertiary', MaterialDynamicColors.onTertiary),
      tertiaryContainer: role(
        'tertiaryContainer',
        MaterialDynamicColors.tertiaryContainer,
      ),
      onTertiaryContainer: role(
        'onTertiaryContainer',
        MaterialDynamicColors.onTertiaryContainer,
      ),
      tertiaryFixed: role('tertiaryFixed', MaterialDynamicColors.tertiaryFixed),
      tertiaryFixedDim: role(
        'tertiaryFixedDim',
        MaterialDynamicColors.tertiaryFixedDim,
      ),
      onTertiaryFixed: role(
        'onTertiaryFixed',
        MaterialDynamicColors.onTertiaryFixed,
      ),
      onTertiaryFixedVariant: role(
        'onTertiaryFixedVariant',
        MaterialDynamicColors.onTertiaryFixedVariant,
      ),
      error: role('error', MaterialDynamicColors.error),
      onError: role('onError', MaterialDynamicColors.onError),
      errorContainer: role(
        'errorContainer',
        MaterialDynamicColors.errorContainer,
      ),
      onErrorContainer: role(
        'onErrorContainer',
        MaterialDynamicColors.onErrorContainer,
      ),
      surface: role('surface', MaterialDynamicColors.surface),
      onSurface: role('onSurface', MaterialDynamicColors.onSurface),
      onSurfaceVariant: role(
        'onSurfaceVariant',
        MaterialDynamicColors.onSurfaceVariant,
      ),
      surfaceDim: role('surfaceDim', MaterialDynamicColors.surfaceDim),
      surfaceBright: role('surfaceBright', MaterialDynamicColors.surfaceBright),
      surfaceContainerLowest: role(
        'surfaceContainerLowest',
        MaterialDynamicColors.surfaceContainerLowest,
      ),
      surfaceContainerLow: role(
        'surfaceContainerLow',
        MaterialDynamicColors.surfaceContainerLow,
      ),
      surfaceContainer: role(
        'surfaceContainer',
        MaterialDynamicColors.surfaceContainer,
      ),
      surfaceContainerHigh: role(
        'surfaceContainerHigh',
        MaterialDynamicColors.surfaceContainerHigh,
      ),
      surfaceContainerHighest: role(
        'surfaceContainerHighest',
        MaterialDynamicColors.surfaceContainerHighest,
      ),
      outline: role('outline', MaterialDynamicColors.outline),
      outlineVariant: role(
        'outlineVariant',
        MaterialDynamicColors.outlineVariant,
      ),
      // Android does not expose these roles; they come from the system's
      // tonal palettes.
      inverseSurface: Color(
        MaterialDynamicColors.inverseSurface.getArgb(scheme),
      ),
      onInverseSurface: Color(
        MaterialDynamicColors.inverseOnSurface.getArgb(scheme),
      ),
      inversePrimary: Color(
        MaterialDynamicColors.inversePrimary.getArgb(scheme),
      ),
      shadow: Color(MaterialDynamicColors.shadow.getArgb(scheme)),
      scrim: Color(MaterialDynamicColors.scrim.getArgb(scheme)),
      surfaceTint: primaryColor,
    );
  }

  static const _roleNames = <String>{
    'primary',
    'onPrimary',
    'primaryContainer',
    'onPrimaryContainer',
    'primaryFixed',
    'primaryFixedDim',
    'onPrimaryFixed',
    'onPrimaryFixedVariant',
    'secondary',
    'onSecondary',
    'secondaryContainer',
    'onSecondaryContainer',
    'secondaryFixed',
    'secondaryFixedDim',
    'onSecondaryFixed',
    'onSecondaryFixedVariant',
    'tertiary',
    'onTertiary',
    'tertiaryContainer',
    'onTertiaryContainer',
    'tertiaryFixed',
    'tertiaryFixedDim',
    'onTertiaryFixed',
    'onTertiaryFixedVariant',
    'error',
    'onError',
    'errorContainer',
    'onErrorContainer',
    'surface',
    'onSurface',
    'onSurfaceVariant',
    'surfaceDim',
    'surfaceBright',
    'surfaceContainerLowest',
    'surfaceContainerLow',
    'surfaceContainer',
    'surfaceContainerHigh',
    'surfaceContainerHighest',
    'outline',
    'outlineVariant',
  };

  static Map<String, int> _parseRoles(Object? raw) {
    if (raw is! Map) return const {};
    return Map<String, int>.unmodifiable({
      for (final MapEntry(:key, :value) in raw.entries)
        if (key is String && _roleNames.contains(key) && value is int)
          key: _unsignedArgb(value),
    });
  }

  /// Android sends colors as signed 32-bit ints.
  static int _unsignedArgb(int color) => color & 0xFFFFFFFF;

  @override
  bool operator ==(Object other) =>
      other is SystemColorPalette &&
      mapEquals(lightRoles, other.lightRoles) &&
      mapEquals(darkRoles, other.darkRoles) &&
      paletteNames.every(
        (name) => listEquals(_palettes[name], other._palettes[name]),
      );

  @override
  int get hashCode => Object.hash(
    Object.hashAll(paletteNames.expand((name) => _palettes[name]!)),
    Object.hashAllUnordered(lightRoles.entries.map((e) => (e.key, e.value))),
    Object.hashAllUnordered(darkRoles.entries.map((e) => (e.key, e.value))),
  );
}
