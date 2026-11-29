import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/data/schedule_entry_repository.dart';
import 'package:dualmate/schedule/data/schedule_query_information_repository.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/data/timetable_repository.dart';
import 'package:dualmate/schedule/model/timetable_configuration.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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

  test(
    'an invalid child marks the combined timetable setup as invalid',
    () async {
      final configs = _Timetables([
        _configuration(
          ScheduleSourceType.Ical,
          'https://example.com/calendar.ics',
        ),
        _configuration(ScheduleSourceType.Rapla, 'invalid-url'),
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
    },
  );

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
  group('clearScheduleCache', () {
    test('deletes entries and query information', () async {
      final entryRepo = _RecordingEntryRepository();
      final queryRepo = _RecordingQueryInformationRepository();
      final provider = ScheduleSourceProvider(
        _FakePreferencesProvider(),
        false,
        entryRepo,
        queryRepo,
      );

      await provider.clearScheduleCache();

      expect(entryRepo.deleteAllCalls, 1);
      expect(queryRepo.deleteAllCalls, 1);
    });
  });

  group('wouldChangeTo', () {
    ScheduleSourceProvider _makeUnconfiguredProvider() =>
        ScheduleSourceProvider(
          _FakePreferencesProvider(),
          false,
          _RecordingEntryRepository(),
          _RecordingQueryInformationRepository(),
        );

    test('reports no change for None type with empty value', () {
      final provider = _makeUnconfiguredProvider();
      expect(provider.wouldChangeTo(ScheduleSourceType.None, ''), isFalse);
    });

    test('reports no change for configured type with empty value', () {
      final provider = _makeUnconfiguredProvider();
      expect(provider.wouldChangeTo(ScheduleSourceType.Rapla, ''), isFalse);
    });

    test('reports change for configured type with non-empty value', () {
      final provider = _makeUnconfiguredProvider();
      expect(
        provider.wouldChangeTo(
          ScheduleSourceType.Rapla,
          'https://rapla.dhbw-karlsruhe.de/rapla?page=calendar&user=test&file=TINF25B4',
        ),
        isTrue,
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

    test('serializes overlapping visibility updates without losing either', () async {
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
    });
  });
}

ScheduleSourceProvider _provider(_Timetables configs) => ScheduleSourceProvider(
  _FakePreferencesProvider(),
  true,
  _RecordingEntryRepository(),
  _RecordingQueryInformationRepository(),
  timetableRepository: configs,
);
TimetableConfiguration _configuration(ScheduleSourceType type, String value) =>
    TimetableConfiguration(
      id: type.name,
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
  Future<void> save(List<TimetableConfiguration> value) async {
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

class _RecordingEntryRepository implements ScheduleEntryRepository {
  int deleteAllCalls = 0;

  @override
  Future<void> deleteAllScheduleEntries() async {
    deleteAllCalls += 1;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingQueryInformationRepository
    implements ScheduleQueryInformationRepository {
  int deleteAllCalls = 0;

  @override
  Future<void> deleteAllQueryInformation() async {
    deleteAllCalls += 1;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
