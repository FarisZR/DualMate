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
  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    enableDrag: false,
    builder: (_) => _ThemePicker(model: model),
  );
}

class _ThemePicker extends StatefulWidget {
  const _ThemePicker({required this.model});
  final RootViewModel model;

  @override
  State<_ThemePicker> createState() => _ThemePickerState();
}

class _ThemePickerState extends State<_ThemePicker> {
  bool _saving = false;
  bool _failed = false;

  Future<void> _select(AppTheme theme) async {
    if (_saving) return;
    if (theme != widget.model.appTheme) {
      setState(() {
        _saving = true;
        _failed = false;
      });
      try {
        await widget.model.setAppTheme(theme);
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _saving = false;
          _failed = true;
        });
        return;
      }
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    return PopScope(
      canPop: !_saving,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.selectThemeDialogTitle,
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
                      title: Text(themeLabel(l, theme)),
                      selected: theme == widget.model.appTheme,
                      trailing: theme == widget.model.appTheme
                          ? const Icon(Icons.check_circle_rounded)
                          : null,
                      enabled: !_saving,
                      onTap: () => _select(theme),
                    ),
                ],
              ),
              if (_failed)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      l.timetableSaveError,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
