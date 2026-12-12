import 'package:dualmate/canteen/business/canteen_location_service.dart';
import 'package:dualmate/canteen/model/canteen_location.dart';
import 'package:dualmate/canteen/ui/widgets/canteen_location_subtitle.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/widgets/grouped_list.dart';
import 'package:flutter/material.dart';

class SelectCanteenLocationDialog {
  final CanteenLocationService _locationService;

  SelectCanteenLocationDialog(this._locationService);

  Future<void> show(BuildContext context) async {
    final selected = await _locationService.getSelectedLocation();
    if (!context.mounted) return;
    var current = selected;
    final result = await showModalBottomSheet<CanteenLocation>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          final l = L.of(context);
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l.settingsSetupCanteenLocation,
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 8),
                          Text(l.onboardingCanteenLocationDescription),
                          const SizedBox(height: 16),
                          RadioGroup<CanteenLocation>(
                            groupValue: current,
                            onChanged: (value) {
                              if (value != null)
                                setState(() => current = value);
                            },
                            child: GroupedList(
                              children: [
                                for (final location
                                    in _locationService.supportedLocations())
                                  RadioListTile<CanteenLocation>(
                                    value: location,
                                    selected: current == location,
                                    title: Text(location.name),
                                    subtitle: CanteenLocationSubtitle(
                                      location: location,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: OverflowBar(
                      alignment: MainAxisAlignment.end,
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text(l.dialogCancel),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(context, current),
                          child: Text(l.dialogOk),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (result != null && result != selected) {
      await _locationService.setSelectedLocation(result);
    }
  }
}
