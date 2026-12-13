import 'package:dualmate/common/data/database_access.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/data/preferences/preferences_access.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/data/preferences/secure_storage_access.dart';
import 'package:dualmate/dualis/model/credentials.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/data/schedule_entry_repository.dart';
import 'package:dualmate/schedule/data/schedule_query_information_repository.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dualmate/schedule/data/schedule_entry_entity.dart';
import 'package:dualmate/schedule/data/schedule_query_information_entity.dart';
import 'package:dualmate/schedule/data/timetable_repository.dart';
import 'package:dualmate/schedule/model/pending_timetable_rename.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/model/schedule_query_information.dart';
import 'package:dualmate/schedule/model/timetable_configuration.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Writes rows as an earlier refresh or app version would have left them.
Future<void> insertScheduleRows(
  DatabaseAccess access,
  Iterable<ScheduleEntry> entries, {
  ScheduleQueryInformation? coverage,
}) {
  return access.transaction((tx) async {
    for (final entry in entries) {
      entry.id = await tx.insert(
        ScheduleEntryEntity.tableName(),
        ScheduleEntryEntity.fromModel(entry).toMap()..remove('id'),
      );
    }
    if (coverage != null) {
      await tx.insert(
        ScheduleQueryInformationEntity.tableName(),
        ScheduleQueryInformationEntity.fromModel(coverage).toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  });
}

/// An in-memory timetable configuration without the schedule tables.
class TestTimetables extends Fake implements TimetableRepository {
  List<TimetableConfiguration> sources;
  int revision;

  TestTimetables([this.sources = const [], this.revision = 1]);

  @override
  Future<List<TimetableConfiguration>> load() async => sources;

  @override
  Future<TimetableSnapshot> loadSnapshot() async =>
      TimetableSnapshot(sources, revision);

  @override
  Future<void> save(
    List<TimetableConfiguration> sources, {
    List<ScheduleEntry> seedEntries = const [],
  }) async {
    this.sources = sources;
    revision++;
  }

  @override
  Future<List<PendingTimetableRename>> loadPendingRenames() async => const [];
}

class EmptyTimetables extends TestTimetables {
  @override
  Future<Map<String, List<String>>> moduleNames() async => {};
  @override
  PreferencesProvider get preferences => _EmptyPreferences();
}

class _EmptyPreferences implements PreferencesProvider {
  @override
  Future<Credentials> loadDualisCredentials() async => Credentials('', '');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

mixin StubRenameScheduleProvider implements ScheduleProvider {
  @override
  void addRenamesCallback(ScheduleRenamesCallback cb) {}
  @override
  void removeRenamesCallback(ScheduleRenamesCallback cb) {}
  @override
  Future<List<PendingTimetableRename>> loadPendingRenames() async => const [];
}

/// The production schedule stack on an in-memory test database.
class ScheduleTestStack {
  static const sourceId = 'rapla:test';

  final DatabaseAccess access;
  final PreferencesProvider preferences;
  final TimetableRepository timetables;
  final ScheduleSourceProvider sources;
  final ScheduleProvider provider;

  ScheduleTestStack._(
    this.access,
    this.preferences,
    this.timetables,
    this.sources,
    this.provider,
  );

  static Future<ScheduleTestStack> open(
    ScheduleSource? remote, {
    Set<String> hidden = const {},
    List<TimetableConfiguration>? configurations,
  }) async {
    sqfliteFfiInit();
    final db = await DatabaseAccess.open(
      inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    addTearDown(db.close);
    SharedPreferences.setMockInitialValues({});
    final preferences = PreferencesProvider(
      PreferencesAccess(),
      SecureStorageAccess(),
    );
    final access = DatabaseAccess(database: db);
    final timetables = TimetableRepository(access, preferences);
    await timetables.save(
      configurations ??
          [
            TimetableConfiguration(
              id: sourceId,
              label: 'Test',
              type: ScheduleSourceType.Rapla,
              value: 'https://rapla.example/rapla?key=test',
              includeAll: true,
              exceptions: hidden,
            ),
          ],
    );
    final sources = ScheduleSourceProvider(preferences, true, timetables);
    await sources.setupScheduleSource();
    if (remote != null) sources.usePerformanceFixtureSource(remote);
    final provider = ScheduleProvider(
      sources,
      ScheduleEntryRepository(access),
      ScheduleQueryInformationRepository(access),
      preferences,
      timetables,
    );
    return ScheduleTestStack._(
      access,
      preferences,
      timetables,
      sources,
      provider,
    );
  }
}

/// A schedule source that answers every query with an empty schedule.
class EmptyScheduleSource implements ScheduleSource {
  final bool _canQuery;

  EmptyScheduleSource({bool canQuery = true}) : _canQuery = canQuery;

  @override
  bool canQuery() => _canQuery;

  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? cancellationToken,
  ]) async => ScheduleQueryResult(Schedule(), const []);
}

/// A configured source provider around one [ScheduleSource]; every other
/// call is unexpected.
class FakeScheduleSourceProvider implements ScheduleSourceProvider {
  @override
  final ScheduleSource currentScheduleSource;
  @override
  List<TimetableConfiguration> timetables;
  bool valid;
  final _callbacks = <OnDidChangeScheduleSource>[];

  FakeScheduleSourceProvider({
    ScheduleSource? source,
    this.valid = true,
    this.timetables = const [],
  }) : currentScheduleSource = source ?? EmptyScheduleSource();

  @override
  ScheduleSourceType get currentScheduleSourceType => ScheduleSourceType.None;

  @override
  bool didSetupCorrectly() => valid;

  @override
  Future<bool> setupScheduleSource() async => valid;

  @override
  void addDidChangeScheduleSourceCallback(OnDidChangeScheduleSource callback) =>
      _callbacks.add(callback);

  @override
  void removeDidChangeScheduleSourceCallback(
    OnDidChangeScheduleSource callback,
  ) => _callbacks.remove(callback);

  void emitSourceChanged({bool valid = true}) {
    this.valid = valid;
    for (final callback in List.of(_callbacks)) {
      callback(currentScheduleSource, valid);
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnsupportedError(
    'Unexpected ScheduleSourceProvider call: $invocation',
  );
}
