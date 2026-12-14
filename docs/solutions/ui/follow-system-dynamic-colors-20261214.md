---
title: Use the phone's own dynamic color palette instead of re-seeding it
date: 2026-12-14
type: ui-fix
---

# Problem

With the monochrome ("white") color style in Wallpaper & style, DualMate
showed cyan buttons and blue-black surfaces in dark mode instead of gray.

The app read one color (`system_accent1_600`) and passed it to
`ColorScheme.fromSeed`. Flutter's default tonal spot variant only keeps the
seed's hue and always applies its own chroma (36 for primary, about 6 for
surfaces). A gray seed has almost no chroma, but its HCT hue is about 209.5°
(cyan-blue). Tonal spot turned that into a strong cyan palette. Other system
styles (vibrant, expressive, neutral, contrast levels) were also only
approximated.

# Solution

DualMate now uses the colors Android already generated, without deriving new
ones:

- `MainActivity` answers `getSystemColors` on the `com.fariszr.dualmate/theme`
  channel through `SystemColors.readFromSystem` (`theme/SystemColors.kt`).
  - Android 12+: the five tonal palettes `system_accent1..3` and
    `system_neutral1..2`, ordered by Material tone 0, 10, ..., 95, 99, 100.
  - Android 14+: also the finished light and dark Material 3 roles
    (`system_primary_light`, `system_surface_container_dark`,
    `system_primary_fixed`, ...). They already reflect the chosen style and
    contrast setting.
- `SystemColorPalette` (`lib/common/ui/system_color_palette.dart`) parses that
  result and builds the `ColorScheme`. Android 14+ roles are used exactly.
  Roles Android does not expose (inverse surface/primary, shadow, scrim) and
  all roles on Android 12–13 come from the system palettes with the standard
  Material 3 role tones.
- `ColorPalettes.buildTheme(..., systemColors:)` uses that scheme. Android 11
  and older still get the DualMate red seed.
- The palette compares by value, so the refresh on every app resume does not
  rebuild `MaterialApp` unless the system colors actually changed.

# Tests

- `test/common/ui/system_color_palette_test.dart`: parsing, monochrome stays
  gray in both brightnesses, Android 12–13 tone mapping, exact Android 14+
  roles, value equality, and `buildTheme` wiring.
- `android/app/src/test/java/com/fariszr/dualmate/theme/SystemColorsTest.kt`:
  palette tone order and light/dark role split.
