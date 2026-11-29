import 'package:dualmate/canteen/business/canteen_location_service.dart';
import 'package:dualmate/canteen/data/canteen_meal_repository.dart';
import 'package:dualmate/canteen/model/canteen_location.dart';
import 'package:dualmate/common/data/database_access.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';

class TestCanteenLocationService extends CanteenLocationService {
  TestCanteenLocationService({
    CanteenLocation? initialLocation,
    String? legacySelected,
    String? legacyCache,
    CanteenMealRepository? repository,
  }) : super(
         _LegacyCanteenPreferences(
           legacySelected ?? initialLocation?.id,
           legacyCache,
         ),
         repository ?? _InMemorySelectionRepository(),
       );
}

class _InMemorySelectionRepository extends CanteenMealRepository {
  _InMemorySelectionRepository() : super(DatabaseAccess());

  CanteenCacheSelection? _selection;

  @override
  Future<CanteenCacheSelection?> readLocation() async => _selection;

  @override
  Future<CanteenCacheSelection> initializeLocation(
    String? configuredId,
    String? legacyCacheId,
  ) async {
    return _selection ??= (configuredId: configuredId, revision: 0);
  }

  @override
  Future<void> selectLocation(String locationId) async {
    final current = _selection!;
    if (current.configuredId != locationId) {
      _selection = (configuredId: locationId, revision: current.revision + 1);
    }
  }
}

class _LegacyCanteenPreferences implements PreferencesProvider {
  final String? selectedLocationId;
  final String? cachedLocationId;

  _LegacyCanteenPreferences(this.selectedLocationId, this.cachedLocationId);

  @override
  Future<String?> getSelectedCanteenLocationId() async => selectedLocationId;

  @override
  Future<String?> getCachedCanteenLocationId() async => cachedLocationId;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
