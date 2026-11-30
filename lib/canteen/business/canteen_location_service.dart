import 'dart:async';

import 'package:dualmate/canteen/model/canteen_location.dart';
import 'package:dualmate/canteen/data/canteen_meal_repository.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';

class CanteenLocationService {
  final PreferencesProvider _preferencesProvider;
  final CanteenMealRepository _repository;
  final StreamController<CanteenLocation> _selectedLocationChanges =
      StreamController<CanteenLocation>.broadcast();

  CanteenLocationService(this._preferencesProvider, this._repository);

  Stream<CanteenLocation> get selectedLocationChanges =>
      _selectedLocationChanges.stream;

  Future<CanteenCacheSelection> readSelection() async {
    final current = await _repository.readLocation();
    if (current != null) return current;
    final configuredId = await _preferencesProvider
        .getSelectedCanteenLocationId();
    final legacyCacheId = await _preferencesProvider
        .getCachedCanteenLocationId();
    return _repository.initializeLocation(
      CanteenLocations.supportedFromId(configuredId)?.id,
      legacyCacheId,
    );
  }

  Future<CanteenLocation?> getConfiguredLocation() async {
    return CanteenLocations.supportedFromId(
      (await readSelection()).configuredId,
    );
  }

  Future<CanteenLocation> getSelectedLocation() async {
    return await getConfiguredLocation() ?? CanteenLocations.defaultLocation;
  }

  Future<void> setSelectedLocation(CanteenLocation location) async {
    await readSelection();
    await _repository.selectLocation(location.id);
    _selectedLocationChanges.add(location);
  }

  List<CanteenLocation> supportedLocations() {
    return List<CanteenLocation>.unmodifiable(CanteenLocations.supported);
  }
}
