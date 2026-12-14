import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/schedule/business/schedule_source_identity.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/model/schedule_query_information.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/data/timetable_repository.dart';
import 'package:dualmate/schedule/model/timetable_configuration.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/invalid_schedule_source.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:flutter_test/flutter_test.dart';

import '../schedule_test_data.dart';

void main() {
  test(
    'createSource returns InvalidScheduleSource for None even with a valid iCal URL',
    () async {
      final provider = _provider(_Timetables(const []));
      final source = await provider.createSource(
        _configuration(
          ScheduleSourceType.None,
          'https://example.com/calendar.ics',
        ),
      );
      expect(source, isA<InvalidScheduleSource>());
      expect(source.canQuery(), isFalse);
    },
  );

  test(
    'removing the final timetable stays invalid after the save notification',
    () async {
      final provider = _provider(
        _Timetables([
          _configuration(
            ScheduleSourceType.Ical,
            'https://example.com/calendar.ics',
          ),
        ]),
      );
      await provider.setupScheduleSource();
      expect(provider.didSetupCorrectly(), isTrue);
      final setupResults = <bool>[];
      provider.addDidChangeScheduleSourceCallback(
        (_, success) => setupResults.add(success),
      );

      await provider.saveTimetables([]);
      provider.fireScheduleSourceChanged();

      expect(setupResults, [false, false]);
      expect(provider.didSetupCorrectly(), isFalse);
      expect(provider.currentScheduleSource.canQuery(), isFalse);
      expect(provider.activeSourceIdentities, isEmpty);
    },
  );

  test('an invalid main timetable marks the setup as invalid', () async {
    final configs = _Timetables([
      _configuration(ScheduleSourceType.Rapla, 'invalid-url'),
      _configuration(ScheduleSourceType.Ical, 'https://example.com/b.ics'),
    ]);
    final provider = _provider(configs);
    bool? setupSuccess;
    provider.addDidChangeScheduleSourceCallback(
      (_, success) => setupSuccess = success,
    );
    expect(await provider.setupScheduleSource(), isFalse);
    expect(provider.didSetupCorrectly(), isFalse);
    expect(provider.currentScheduleSource.canQuery(), isFalse);
    expect(setupSuccess, isFalse);
  });

  test('two iCal timetables stay distinct', () async {
    final first = _configuration(
      ScheduleSourceType.Ical,
      'https://a.test/a.ics',
    );
    final second = _configuration(
      ScheduleSourceType.Ical,
      'https://b.test/b.ics',
    );
    final provider = _provider(_Timetables([first, second]));

    expect(await provider.setupScheduleSource(), isTrue);
    expect(provider.activeSourceIdentities, [first.id, second.id]);
  });

  test(
    'source callbacks during Save keep the active performance fixture',
    () async {
      final config = _configuration(
        ScheduleSourceType.Ical,
        'https://example.com/calendar.ics',
      );
      final provider = _provider(_Timetables([config]));
      final fixture = _Fixture();
      provider.usePerformanceFixtureSource(fixture);
      final notified = <ScheduleSource>[];
      provider.addDidChangeScheduleSourceCallback(
        (source, _) => notified.add(source),
      );
      await provider.saveTimetables([config.withModule('Math', true)]);
      expect(provider.currentScheduleSource, same(fixture));
      expect(notified, [same(fixture)]);
    },
  );
  test(
    'choosing an additional timetable as primary keeps its module choices',
    () async {
      const primaryUrl = 'https://example.com/primary.ics';
      const secondaryUrl = 'https://example.com/secondary.ics';
      final secondary = TimetableConfiguration(
        id: ScheduleSourceIdentity.create(
          ScheduleSourceType.Ical,
          secondaryUrl,
        ),
        label: 'B6',
        type: ScheduleSourceType.Ical,
        value: secondaryUrl,
        exceptions: {'Math'},
      );
      final configs = _Timetables([
        TimetableConfiguration(
          id: ScheduleSourceIdentity.create(
            ScheduleSourceType.Ical,
            primaryUrl,
          ),
          label: 'B4',
          type: ScheduleSourceType.Ical,
          value: primaryUrl,
          includeAll: true,
        ),
        secondary,
      ]);

      await _provider(configs).setupForIcal(secondaryUrl);

      final primary = configs.configurations.first;
      expect(primary.id, secondary.id);
      expect(primary.label, 'B6');
      expect(primary.includes('Math'), isTrue);
      expect(primary.includes('Physics'), isFalse);
    },
  );

  group('clearScheduleCache', () {
    test('deletes entries and query information', () async {
      final stack = await ScheduleTestStack.open(_Fixture());
      final start = DateTime(2026, 11, 23);
      final end = DateTime(2026, 11, 30);
      await insertScheduleRows(stack.access, [
        ScheduleEntry(
          start: start,
          end: start.add(const Duration(hours: 1)),
          title: 'Math',
          details: '',
          professor: '',
          room: '',
          type: ScheduleEntryType.Class,
          sourceIdentity: ScheduleTestStack.sourceId,
        ),
      ], coverage: ScheduleQueryInformation(start, end, start));

      await stack.sources.clearScheduleCache();

      expect(
        (await stack.provider.getUnfilteredCachedSchedule(start, end)).entries,
        isEmpty,
      );
      expect(
        await stack.provider.getLastQueryTimeForWindow(start, end),
        isNull,
      );
    });
  });

  group('setModuleIncluded', () {
    ScheduleEntry makeEntry(String title, {String sourceIdentity = ''}) =>
        ScheduleEntry(
          start: DateTime(2026, 6, 24, 8, 0),
          end: DateTime(2026, 6, 24, 9, 30),
          title: title,
          details: '',
          professor: '',
          room: '',
          type: ScheduleEntryType.Class,
          sourceIdentity: sourceIdentity,
        );

    test('hides and restores a class on the primary timetable', () async {
      final primary = TimetableConfiguration(
        id: 'rapla:b4',
        label: 'TINF25B4',
        type: ScheduleSourceType.Rapla,
        value: 'https://example.com/rapla?key=b4',
        includeAll: true,
      );
      final configs = _Timetables([primary]);
      final provider = _provider(configs);
      final entry = makeEntry('Math', sourceIdentity: 'rapla:b4');

      expect(await provider.setModuleIncluded(entry, false), isTrue);
      expect(configs.configurations.single.includes('Math'), isFalse);
      expect(configs.saveCalls, 1);

      expect(await provider.setModuleIncluded(entry, true), isTrue);
      expect(configs.configurations.single.includes('Math'), isTrue);
      expect(configs.saveCalls, 2);
    });

    test(
      'targets only the matching source and falls back to primary when empty',
      () async {
        final primary = TimetableConfiguration(
          id: 'rapla:b4',
          label: 'TINF25B4',
          type: ScheduleSourceType.Rapla,
          value: 'https://example.com/rapla?key=b4',
          includeAll: true,
        );
        final additional = TimetableConfiguration(
          id: 'ical:b6',
          label: 'TINF25B6',
          type: ScheduleSourceType.Ical,
          value: 'https://example.com/b6.ics',
          includeAll: false,
          exceptions: {'Math'},
        );
        final configs = _Timetables([primary, additional]);
        final provider = _provider(configs);

        expect(
          await provider.setModuleIncluded(
            makeEntry('Math', sourceIdentity: 'ical:b6'),
            false,
          ),
          isTrue,
        );
        expect(configs.configurations.first.includes('Math'), isTrue);
        expect(configs.configurations.last.includes('Math'), isFalse);

        expect(
          await provider.setModuleIncluded(makeEntry('Physics'), false),
          isTrue,
        );
        expect(configs.configurations.first.includes('Physics'), isFalse);
        expect(configs.configurations.last.includes('Physics'), isFalse);
      },
    );

    test(
      'returns false without saving when already in target state or unmatched',
      () async {
        final primary = TimetableConfiguration(
          id: 'rapla:b4',
          label: 'TINF25B4',
          type: ScheduleSourceType.Rapla,
          value: 'https://example.com/rapla?key=b4',
          includeAll: true,
          exceptions: {'Math'},
        );
        final configs = _Timetables([primary]);
        final provider = _provider(configs);

        expect(
          await provider.setModuleIncluded(
            makeEntry('Math', sourceIdentity: 'rapla:b4'),
            false,
          ),
          isFalse,
        );
        expect(
          await provider.setModuleIncluded(
            makeEntry('Math', sourceIdentity: 'unknown:source'),
            false,
          ),
          isFalse,
        );
        expect(configs.saveCalls, 0);
      },
    );

    test(
      'serializes overlapping visibility updates without losing either',
      () async {
        final primary = TimetableConfiguration(
          id: 'rapla:b4',
          label: 'TINF25B4',
          type: ScheduleSourceType.Rapla,
          value: 'https://example.com/rapla?key=b4',
          includeAll: true,
        );
        final configs = _Timetables([primary]);
        final provider = _provider(configs);

        final results = await Future.wait([
          provider.setModuleIncluded(
            makeEntry('Math', sourceIdentity: 'rapla:b4'),
            false,
          ),
          provider.setModuleIncluded(
            makeEntry('Physics', sourceIdentity: 'rapla:b4'),
            false,
          ),
        ]);

        expect(results, [true, true]);
        expect(configs.configurations.single.includes('Math'), isFalse);
        expect(configs.configurations.single.includes('Physics'), isFalse);
      },
    );
  });
}

ScheduleSourceProvider _provider(_Timetables configs) =>
    ScheduleSourceProvider(_FakePreferencesProvider(), true, configs);
TimetableConfiguration _configuration(ScheduleSourceType type, String value) =>
    TimetableConfiguration(
      id: ScheduleSourceIdentity.create(type, value),
      label: type.name,
      type: type,
      value: value,
    );

class _Timetables implements TimetableRepository {
  List<TimetableConfiguration> configurations;
  int saveCalls = 0;
  _Timetables(this.configurations);
  @override
  Future<List<TimetableConfiguration>> load() async => configurations;
  @override
  Future<TimetableSnapshot> loadSnapshot() async =>
      TimetableSnapshot(configurations, 1);
  @override
  Future<void> save(
    List<TimetableConfiguration> value, {
    List<ScheduleEntry> seedEntries = const [],
  }) async {
    saveCalls += 1;
    configurations = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Fixture implements ScheduleSource {
  @override
  bool canQuery() => true;
  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? token,
  ]) async => ScheduleQueryResult(Schedule(), []);
}

class _FakePreferencesProvider implements PreferencesProvider {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
