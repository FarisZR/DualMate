import 'package:dualmate/canteen/model/canteen_location.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test_canteen_location_service.dart';

void main() {
  test(
    'invalid configured location id does not fall back as configured',
    () async {
      final service = TestCanteenLocationService(
        legacySelected: 'not-supported',
      );

      expect(await service.getConfiguredLocation(), isNull);
      expect(
        await service.getSelectedLocation(),
        CanteenLocations.defaultLocation,
      );
    },
  );

  test('supported locations include all DHBW.app canteen choices', () {
    final ids = CanteenLocations.supported
        .map((location) => location.id)
        .toSet();

    expect(
      ids,
      containsAll(<String>{
        CanteenLocations.karlsruheId,
        'heilbronn_bildungscampus',
        'mannheim_mensaria_metropol',
        'mannheim_mensaria_wohlgelegen',
        'mannheim_dhbw_eppelheim',
        'mosbach_tannenhof',
        'stuttgart_central',
        'ravensburg',
        'villingen_schwenningen',
        'loerrach',
        'horb',
        'heidenheim',
        'friedrichshafen_fallenbrunnen',
      }),
    );
  });

  test('supported locations do not include duplicate Karlsruhe choices', () {
    final karlsruheLocations = CanteenLocations.supported.where(
      (location) => location.name == 'DHBW Karlsruhe',
    );

    expect(karlsruheLocations, hasLength(1));
    expect(karlsruheLocations.single.id, CanteenLocations.karlsruheId);
    expect(karlsruheLocations.single.usesDhbwApp, isFalse);
  });

  test('notifies listeners when selected location changes', () async {
    final service = TestCanteenLocationService();
    final changes = <CanteenLocation>[];
    final subscription = service.selectedLocationChanges.listen(changes.add);
    addTearDown(subscription.cancel);
    final location = CanteenLocations.fromId('mannheim_mensaria_metropol');

    await service.setSelectedLocation(location);
    await Future<void>.delayed(Duration.zero);

    expect(await service.getSelectedLocation(), location);
    expect(changes, <CanteenLocation>[location]);
  });
}
