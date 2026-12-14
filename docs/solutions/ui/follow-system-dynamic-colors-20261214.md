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

The existing theme channel calls `SystemColors.read` on Android 12 and newer.
It reads the five system palettes in Material tone order. On Android 14+
it also reads the light and dark roles, including fixed colors, using the
same names as Material's `DynamicColor.name`.

`systemColorSchemes` uses each supplied role directly. For missing roles and
Android 12–13, Material resolves tones from the five palettes. Android 11
and older keep DualMate red. Flutter compares the light and dark schemes
by value, so unchanged colors on resume skip the app rebuild.

# Tests

- `system_color_palette_test.dart` covers neutral and colorful themes,
  Android 14 overrides, unchanged colors on resume and unavailable palettes.
- `SystemColorsTest.kt` checks resource order and light, dark and fixed roles.
