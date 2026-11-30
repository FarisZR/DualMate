import 'dart:convert';

import 'package:dualmate/canteen/service/dhbw_app_canteen_source.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _menu(String date, String meal) => {
  'date': date,
  'closed': false,
  'starters': [],
  'sideOrders': [],
  'desserts': [],
  'mainCourses': [
    {
      'id': meal.hashCode,
      'name': meal,
      'type': 'main',
      'priceStudent': 3.2,
      'allergens': [],
      'additives': [],
    },
  ],
};

void main() {
  test('menus keep their campus date in any device time zone', () async {
    // dhbw.app sends each menu date as midnight in Germany, written in UTC.
    final payload = jsonEncode([
      {
        'mensaInfo': {'id': 4},
        'menus': [
          _menu('2026-11-29T23:00:00.000Z', 'Monday soup'),
          _menu('2026-11-30T23:00:00.000Z', 'Tuesday pasta'),
          _menu('2026-06-28T22:00:00.000Z', 'Summer Monday salad'),
        ],
      },
    ]);
    final source = DhbwAppCanteenSource(
      loadSitePayloadResponse: (uri, token) async => payload,
    );

    final week = await source.loadWeek('CAS', 4, DateTime(2026, 11, 30));
    final summer = await source.loadWeek('CAS', 4, DateTime(2026, 6, 29));

    expect(week[0].meals.map((meal) => meal.name), ['Monday soup']);
    expect(week[1].meals.map((meal) => meal.name), ['Tuesday pasta']);
    expect(summer[0].meals.map((meal) => meal.name), ['Summer Monday salad']);
  });
}
