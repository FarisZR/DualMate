import 'dart:convert';

import 'package:dualmate/canteen/model/daily_menu.dart';
import 'package:dualmate/canteen/model/meal.dart';
import 'package:dualmate/canteen/model/meal_type.dart';
import 'package:dualmate/canteen/service/canteen_request_failed.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:flutter/foundation.dart';
import 'package:http_client_helper/http_client_helper.dart' as http;

typedef DhbwAppSitePayloadResponseLoader = Future<String?> Function(
  Uri uri,
  http.CancellationToken cancellationToken,
);

class DhbwAppCanteenSource {
  static const Duration defaultSitePayloadCacheDuration = Duration(minutes: 5);

  final DhbwAppSitePayloadResponseLoader _loadSitePayloadResponse;
  final Duration sitePayloadCacheDuration;
  final DateTime Function() _now;
  final Map<String, _DhbwAppSitePayloadCacheEntry> _sitePayloadCache =
      <String, _DhbwAppSitePayloadCacheEntry>{};

  DhbwAppCanteenSource({
    DhbwAppSitePayloadResponseLoader? loadSitePayloadResponse,
    this.sitePayloadCacheDuration = defaultSitePayloadCacheDuration,
    DateTime Function()? now,
  }) : _loadSitePayloadResponse =
           loadSitePayloadResponse ?? _defaultLoadSitePayloadResponse,
       _now = now ?? DateTime.now;

  Future<List<DailyMenu>> loadWeek(
    String site,
    int mensaId,
    DateTime weekStart, [
    CancellationToken? cancellationToken,
  ]) async {
    cancellationToken?.throwIfCancelled();

    final sitePayload = await _loadSitePayload(site, cancellationToken);
    cancellationToken?.throwIfCancelled();

    final menus = await compute(
      _parseDhbwAppWeek,
      _DhbwAppWeekParseRequest(
        sitePayload: sitePayload,
        mensaId: mensaId,
        weekStart: toStartOfDay(weekStart),
        noteLegend: site == 'STG' && mensaId == 8
            ? _stuttgartCentralNoteLegend
            : const {},
      ),
      debugLabel: 'dhbwAppCanteenParseWeek',
    );
    cancellationToken?.throwIfCancelled();

    return menus;
  }

  Future<List<dynamic>> _loadSitePayload(
    String site,
    CancellationToken? cancellationToken,
  ) async {
    final cached = _sitePayloadCache[site];
    final now = _now();
    if (cached != null &&
        now.difference(cached.createdAt) < sitePayloadCacheDuration &&
        (cancellationToken == null || cached.isComplete)) {
      return cached.payload;
    }

    if (cancellationToken != null) {
      final payload = await _fetchAndDecodeSitePayload(site, cancellationToken);
      _sitePayloadCache[site] = _DhbwAppSitePayloadCacheEntry(
        createdAt: _now(),
        payload: Future<List<dynamic>>.value(payload),
        isComplete: true,
      );
      return payload;
    }

    final token = CancellationToken();
    final payload = _fetchAndDecodeSitePayload(site, token);
    _sitePayloadCache[site] = _DhbwAppSitePayloadCacheEntry(
      createdAt: now,
      payload: payload,
      isComplete: false,
    );

    try {
      final result = await payload;
      if (_sitePayloadCache[site]?.payload == payload) {
        _sitePayloadCache[site] = _DhbwAppSitePayloadCacheEntry(
          createdAt: now,
          payload: Future<List<dynamic>>.value(result),
          isComplete: true,
        );
      }
      return result;
    } catch (_) {
      if (_sitePayloadCache[site]?.payload == payload) {
        _sitePayloadCache.remove(site);
      }
      rethrow;
    }
  }

  Future<List<dynamic>> _fetchAndDecodeSitePayload(
    String site,
    CancellationToken token,
  ) async {
    final requestCancellationToken = http.CancellationToken();
    String? body;

    try {
      token.setCancellationCallback(requestCancellationToken.cancel);

      body = await _loadSitePayloadResponse(
        Uri.https('api.dhbw.app', '/mensa/$site'),
        requestCancellationToken,
      );
    } on http.OperationCanceledError catch (_) {
      throw OperationCancelledException();
    } on CanteenRequestFailed {
      rethrow;
    } catch (ex, trace) {
      if (requestCancellationToken.isCanceled) {
        throw OperationCancelledException();
      }
      throw CanteenRequestFailed('DHBW.app canteen request failed', ex, trace);
    } finally {
      token.setCancellationCallback(null);
    }

    if (body == null) {
      if (requestCancellationToken.isCanceled) {
        throw OperationCancelledException();
      }
      throw CanteenRequestFailed('DHBW.app canteen request failed');
    }

    return compute(
      _decodeDhbwAppSitePayload,
      body,
      debugLabel: 'dhbwAppCanteenDecodePayload',
    );
  }

  static Future<String?> _defaultLoadSitePayloadResponse(
    Uri uri,
    http.CancellationToken cancellationToken,
  ) async {
    final response = await http.HttpClientHelper.get(
      uri,
      cancelToken: cancellationToken,
    );
    return response?.body;
  }
}

List<dynamic> _decodeDhbwAppSitePayload(String body) {
  final decoded = jsonDecode(body);
  if (decoded is! List) {
    return const <dynamic>[];
  }

  return List<dynamic>.unmodifiable(decoded);
}

List<DailyMenu> _parseDhbwAppWeek(_DhbwAppWeekParseRequest request) {
  final mensaEntry = request.sitePayload
      .whereType<Map<String, dynamic>>()
      .firstWhere(
        (entry) => _mensaInfoId(entry) == request.mensaId,
        orElse: () => const <String, dynamic>{},
      );
  if (mensaEntry.isEmpty) {
    return _emptyWeek(request.weekStart);
  }

  return _menusFromEntry(mensaEntry, request.weekStart, request.noteLegend);
}

int? _mensaInfoId(Map<String, dynamic> entry) {
  final mensaInfo = entry['mensaInfo'];
  if (mensaInfo is! Map) return null;
  final id = mensaInfo['id'];
  if (id is int) return id;
  if (id is num) return id.toInt();
  return null;
}

List<DailyMenu> _menusFromEntry(
  Map<String, dynamic> entry,
  DateTime weekStart,
  Map<String, String> noteLegend,
) {
  final weekEnd = addDays(weekStart, 5);
  final menusByDay = <DateTime, List<Meal>>{};
  final menus = entry['menus'];
  if (menus is List) {
    for (final menu in menus.whereType<Map<String, dynamic>>()) {
      final date = _parseMenuDate(menu['date']);
      if (date == null || date.isBefore(weekStart) || !date.isBefore(weekEnd)) {
        continue;
      }
      final meals = <Meal>[
        ..._mealsFrom(menu, date, 'starters', 'Vorspeise', noteLegend),
        ..._mealsFrom(menu, date, 'mainCourses', 'Hauptgericht', noteLegend),
        ..._mealsFrom(menu, date, 'sideOrders', 'Beilage', noteLegend),
        ..._mealsFrom(menu, date, 'desserts', 'Dessert', noteLegend),
      ];
      menusByDay[date] = meals;
    }
  }

  return List<DailyMenu>.generate(5, (index) {
    final date = addDays(weekStart, index);
    return DailyMenu(date: date, meals: menusByDay[date] ?? <Meal>[]);
  });
}

Iterable<Meal> _mealsFrom(
  Map<String, dynamic> menu,
  DateTime date,
  String key,
  String fallbackCategory,
  Map<String, String> noteLegend,
) {
  final items = menu[key];
  if (items is! List) return const <Meal>[];

  return items.whereType<Map<String, dynamic>>().map((item) {
    final category = item['type']?.toString() ?? fallbackCategory;
    final notes = <String>[
      ..._stringList(item['allergens']),
      ..._stringList(item['additives']),
    ];
    final name = item['name']?.toString() ?? '';
    return Meal(
      date: date,
      name: name,
      category: category,
      price: _price(item),
      notes: noteLegend.isEmpty
          ? notes
          : [for (final note in notes) noteLegend[note] ?? note],
      mealTypes: _mealTypesFrom('$category $name ${notes.join(' ')}'),
    );
  });
}

List<String> _stringList(dynamic values) {
  if (values is! List) return const <String>[];
  return values.map((value) => value.toString()).toList();
}

double _price(Map<String, dynamic> item) {
  final value =
      item['priceStudent'] ?? item['priceEmployee'] ?? item['priceGuest'];
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}

List<MealType> _mealTypesFrom(String value) {
  final normalized = value.toLowerCase();
  final types = <MealType>[];

  if (normalized.contains('vegan')) {
    types.add(MealType.vegan);
  }
  if (normalized.contains('vegetar')) {
    types.add(MealType.vegetarian);
  }
  if (normalized.contains('gefl') || normalized.contains('chicken')) {
    types.add(MealType.poultry);
  }
  if (normalized.contains('rind') || normalized.contains('beef')) {
    types.add(MealType.beef);
  }
  if (normalized.contains('schwein') || normalized.contains('pork')) {
    types.add(MealType.pork);
  }
  if (normalized.contains('fisch') || normalized.contains('fish')) {
    types.add(MealType.fish);
  }

  return types;
}

DateTime? _parseMenuDate(dynamic value) {
  if (value is! String) return null;
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return null;
  if (!parsed.isUtc) return DateTime(parsed.year, parsed.month, parsed.day);
  // dhbw.app writes midnight in Germany (22:00 or 23:00 UTC the day before).
  // Noon of the German day falls on that day in UTC, whatever the device zone.
  final germanNoon = parsed.add(const Duration(hours: 12));
  return DateTime(germanNoon.year, germanNoon.month, germanNoon.day);
}

List<DailyMenu> _emptyWeek(DateTime weekStart) {
  return List<DailyMenu>.generate(5, (index) {
    final date = addDays(weekStart, index);
    return DailyMenu(date: date, meals: const <Meal>[]);
  });
}

class _DhbwAppSitePayloadCacheEntry {
  final DateTime createdAt;
  final Future<List<dynamic>> payload;
  final bool isComplete;

  const _DhbwAppSitePayloadCacheEntry({
    required this.createdAt,
    required this.payload,
    required this.isComplete,
  });
}

class _DhbwAppWeekParseRequest {
  final List<dynamic> sitePayload;
  final int mensaId;
  final DateTime weekStart;
  final Map<String, String> noteLegend;

  const _DhbwAppWeekParseRequest({
    required this.sitePayload,
    required this.mensaId,
    required this.weekStart,
    required this.noteLegend,
  });
}

// Published by Studierendenwerk Stuttgart at
// https://www.studierendenwerk-stuttgart.de/essen/speiseplan/
const _stuttgartCentralNoteLegend = {
  'En': 'Erdnuss',
  'Fi': 'Fisch',
  'GlD': 'Dinkel',
  'GlG': 'Gerste',
  'GlH': 'Hafer',
  'GlKW': 'Khorasan-Weizen',
  'GlR': 'Roggen',
  'GlW': 'Weizen',
  'Kr': 'Krebstiere (Krusten- und Schalentiere)',
  'La': 'Milch und Laktose',
  'Lu': 'Lupine',
  'NuC': 'Cashewnüsse',
  'NuH': 'Haselnüsse',
  'NuM': 'Mandeln',
  'NuMa': 'Macadamianüsse',
  'NuPa': 'Paranüsse',
  'NuPe': 'Pekannüsse',
  'NuPi': 'Pistazien',
  'NuW': 'Walnüsse',
  'Se': 'Sesam',
  'Sf': 'Senf',
  'Sl': 'Sellerie',
  'So': 'Soja',
  'Sw': 'Schwefeldioxid (SO₂) und Sulfite (> 10 mg/kg oder 10 mg/l, als SO₂)',
  'Wt': 'Weichtiere',
  '1': 'mit Konservierungsstoff',
  '2': 'mit Farbstoff',
  '3': 'mit Antioxidationsmittel',
  '4': 'mit Geschmacksverstärker',
  '5': 'geschwefelt',
  '6': 'gewachst',
  '7': 'mit Phosphat',
  '8': 'mit Süßungsmittel',
  '9': 'enthält eine Phenylalaninquelle',
  '10': 'geschwärzt',
  '11': 'mit Alkohol',
  '12': 'mit Nitritpökelsalz',
  '13': 'mit Nitrat',
  '14': 'kann Aktivität und Aufmerksamkeit bei Kindern beeinträchtigen',
  '30': 'aus Fleischstücken zusammengefügt',
  '31': 'aus Fischstücken zusammengefügt',
  'GeR': 'enthält Rindergelatine',
  'Ges': 'enthält Schweinegelatine',
};
