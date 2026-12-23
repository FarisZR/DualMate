import 'package:dualmate/common/data/preferences/app_theme_enum.dart';
import 'package:dualmate/common/ui/system_color_palette.dart';
import 'package:dualmate/common/util/platform_util.dart';
import 'package:dualmate/date_management/ui/theme/dates_agenda_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Color colorScheduleEntryPublicHoliday(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light
    ? const Color(0xffcbcbcb)
    : const Color(0xff515151);

Color colorScheduleEntryClass(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light
    ? const Color(0xffd93633)
    : const Color(0xffa52632);

Color colorScheduleEntryExam(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light
    ? const Color(0xfffdb531)
    : const Color(0xff976a18);

Color colorScheduleEntryOnline(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light
    ? const Color(0xffAFC7EA)
    : const Color(0xff2659A6);

Color colorScheduleEntrySpecialEvent(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light
    ? const Color(0xffc0e2ff)
    : const Color(0xff3572c6);

Color colorScheduleEntryUnknown(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light
    ? const Color(0xffcbcbcb)
    : const Color(0xff515151);

// Neutral, so that it stands out on classes of every color.
Color colorCurrentTimeIndicator(BuildContext context) =>
    Theme.of(context).colorScheme.onSurface;

class ColorPalettes {
  ColorPalettes._();

  /// Builds the app theme. On Android 12 and newer [systemColors] holds the
  /// phone's own dynamic color palette, which is used as is; other devices
  /// get a palette generated from DualMate red.
  static ThemeData buildTheme(
    AppTheme theme, {
    SystemColorSchemes? systemColors,
  }) {
    final brightness = switch (theme) {
      AppTheme.System => PlatformUtil.platformBrightness(),
      AppTheme.Light => Brightness.light,
      AppTheme.Dark => Brightness.dark,
    };
    final isDark = brightness == Brightness.dark;
    final colors =
        (isDark ? systemColors?.dark : systemColors?.light) ??
        ColorScheme.fromSeed(seedColor: main, brightness: brightness);
    final divider = colors.outlineVariant;
    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      dividerColor: divider,
      dividerTheme: DividerThemeData(color: divider),
      appBarTheme: AppBarThemeData(
        backgroundColor: headerColor(colors),
        foregroundColor: colors.onSurface,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
      ),
      // ignore: deprecated_member_use
      progressIndicatorTheme: const ProgressIndicatorThemeData(year2023: false),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: colors.surfaceContainerHighest,
      ),
      extensions: <ThemeExtension<dynamic>>[
        isDark ? DatesAgendaTheme.dark : DatesAgendaTheme.light,
      ],
    );
  }

  /// Background of an app bar and of the controls pinned below it: the page
  /// canvas at rest, and one step above the cards once content scrolls under.
  static WidgetStateColor headerColor(ColorScheme colors) =>
      WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.scrolledUnder)
            ? colors.surfaceContainerHigh
            : colors.surface,
      );

  static const MaterialColor main = MaterialColor(0xffff061c, <int, Color>{
    050: Color(0xFFff838e),
    100: Color(0xFFff6a77),
    200: Color(0xFFff5160),
    300: Color(0xFFff3849),
    400: Color(0xFFff1f33),
    500: Color(0xffff061c),
    600: Color(0xFFe60519),
    700: Color(0xFFcc0516),
    800: Color(0xFFb30414),
    900: Color(0xFF990411),
  });
}
