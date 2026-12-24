import 'package:dualmate/canteen/ui/canteen_page.dart';
import 'package:dualmate/canteen/ui/viewmodels/canteen_view_model.dart';
import 'package:dualmate/canteen/ui/widgets/canteen_help_dialog.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/widgets/content_width.dart';
import 'package:dualmate/ui/navigation/navigation_entry.dart';
import 'package:flutter/material.dart';
import 'package:kiwi/kiwi.dart';

class CanteenNavigationEntry extends NavigationEntry<CanteenViewModel> {
  @override
  Widget icon(BuildContext context) => const Icon(Icons.restaurant_outlined);

  @override
  Widget selectedIcon(BuildContext context) =>
      const Icon(Icons.restaurant_rounded);

  @override
  bool get ownsAppBar => true;

  @override
  CanteenViewModel initViewModel() {
    return CanteenViewModel(
      KiwiContainer().resolve(),
      KiwiContainer().resolve(),
    );
  }

  @override
  Future<void> prepareSection() async {
    await viewModel().prepareForNavigation();
  }

  @override
  String title(BuildContext context) {
    return L.of(context).screenCanteenTitle;
  }

  @override
  Widget build(BuildContext context) {
    return ContentWidth(child: CanteenPage());
  }

  @override
  List<Widget> appBarActions(BuildContext context) {
    return [
      IconButton(
        icon: const Icon(Icons.help_outline),
        onPressed: () => CanteenHelpDialog(viewModel()).show(context),
        tooltip: L.of(context).helpButtonTooltip,
      ),
    ];
  }

  @override
  String get route => "canteen";
}
