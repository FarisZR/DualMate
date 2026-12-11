import 'package:dualmate/common/data/preferences/app_theme_enum.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/viewmodels/root_view_model.dart';
import 'package:dualmate/common/ui/widgets/grouped_list.dart';
import 'package:flutter/material.dart';

String themeLabel(L l, AppTheme theme) => switch (theme) {
  AppTheme.Dark => l.selectThemeDark,
  AppTheme.Light => l.selectThemeLight,
  AppTheme.System => l.selectThemeSystem,
};

Future<void> showThemePicker(BuildContext context, RootViewModel model) async {
  final selected = await showModalBottomSheet<AppTheme>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              L.of(context).selectThemeDialogTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 20),
            GroupedList(
              children: [
                for (final (theme, icon) in const [
                  (AppTheme.System, Icons.brightness_auto_outlined),
                  (AppTheme.Light, Icons.light_mode_outlined),
                  (AppTheme.Dark, Icons.dark_mode_outlined),
                ])
                  ListTile(
                    leading: Icon(icon),
                    title: Text(themeLabel(L.of(context), theme)),
                    selected: theme == model.appTheme,
                    trailing: theme == model.appTheme
                        ? const Icon(Icons.check_circle_rounded)
                        : null,
                    onTap: () => Navigator.pop(context, theme),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (selected != null && selected != model.appTheme) {
    await model.setAppTheme(selected);
  }
}
