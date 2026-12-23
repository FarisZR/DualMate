import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/dualis/ui/dualis_page.dart';
import 'package:dualmate/dualis/ui/viewmodels/study_grades_view_model.dart';
import 'package:dualmate/dualis/ui/widgets/dualis_help_dialog.dart';
import 'package:dualmate/ui/navigation/navigation_entry.dart';
import 'package:flutter/material.dart';
import 'package:kiwi/kiwi.dart';
import 'package:property_change_notifier/property_change_notifier.dart';

class DualisNavigationEntry extends NavigationEntry<StudyGradesViewModel> {
  @override
  Widget icon(BuildContext context) => const Icon(Icons.school_outlined);

  @override
  Widget selectedIcon(BuildContext context) => const Icon(Icons.school_rounded);

  @override
  String title(BuildContext context) {
    return L.of(context).screenDualisTitle;
  }

  @override
  StudyGradesViewModel initViewModel() {
    return StudyGradesViewModel(
      KiwiContainer().resolve(),
      KiwiContainer().resolve(),
      KiwiContainer().resolve(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return const DualisPage();
  }

  @override
  List<Widget> appBarActions(BuildContext context) {
    final model = viewModel();
    return [
      PropertyChangeProvider<StudyGradesViewModel, String>(
        value: model,
        child: PropertyChangeConsumer<StudyGradesViewModel, String>(
          properties: const ['loginState'],
          builder:
              (BuildContext _, StudyGradesViewModel? model, Set<String>? __) {
                if (model == null) return Container();
                return model.loginState != LoginState.LoggedIn
                    ? IconButton(
                        icon: Icon(Icons.help_outline),
                        onPressed: () async {
                          await DualisHelpDialog().show(context);
                        },
                        tooltip: L.of(context).helpButtonTooltip,
                      )
                    : IconButton(
                        icon: const Icon(Icons.logout_rounded),
                        onPressed: () => _confirmLogout(context, model),
                        tooltip: L.of(context).logoutButtonTooltip,
                      );
              },
        ),
      ),
    ];
  }

  Future<void> _confirmLogout(
    BuildContext context,
    StudyGradesViewModel model,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final l = L.of(context);
        return AlertDialog(
          title: Text(l.dualisLogoutTitle),
          content: Text(l.dualisLogoutMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l.dialogCancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.logoutButtonTooltip),
            ),
          ],
        );
      },
    );
    if (confirmed ?? false) await model.logout();
  }

  @override
  String get route => "dualis";
}
