import 'package:dualmate/canteen/business/canteen_location_service.dart';
import 'package:dualmate/canteen/model/canteen_location.dart';
import 'package:dualmate/canteen/ui/widgets/canteen_location_subtitle.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/widgets/app_sheet.dart';
import 'package:dualmate/common/ui/widgets/grouped_list.dart';
import 'package:flutter/material.dart';

/// Picks the canteen. A tap applies the choice and closes the sheet.
class SelectCanteenLocationDialog {
  final CanteenLocationService _locationService;

  SelectCanteenLocationDialog(this._locationService);

  Future<void> show(BuildContext context) async {
    final selected = await _locationService.getSelectedLocation();
    if (!context.mounted) return;
    final result = await showAppSheet<CanteenLocation>(
      context,
      builder: (context) {
        final l = L.of(context);
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: sheetPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SheetTitle(l.settingsSetupCanteenLocation),
                const SizedBox(height: 8),
                Text(l.onboardingCanteenLocationDescription),
                const SizedBox(height: 20),
                GroupedList(
                  color: sheetCardColor(context),
                  children: [
                    for (final location
                        in _locationService.supportedLocations())
                      ListTile(
                        title: Text(location.name),
                        subtitle: CanteenLocationSubtitle(location: location),
                        selected: location == selected,
                        trailing: location == selected
                            ? const Icon(Icons.check_circle_rounded)
                            : null,
                        onTap: () => Navigator.pop(context, location),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    if (result != null && result != selected) {
      await _locationService.setSelectedLocation(result);
    }
  }
}
