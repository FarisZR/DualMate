import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/logging/analytics.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/business/schedule_source_identity.dart';
import 'package:dualmate/schedule/service/dualis/dualis_schedule_source.dart';
import 'package:dualmate/schedule/service/error_report_schedule_source_decorator.dart';
import 'package:dualmate/schedule/service/ical/ical_schedule_source.dart';
import 'package:dualmate/schedule/service/invalid_schedule_source.dart';
import 'package:dualmate/schedule/service/isolate_schedule_source_decorator.dart';
import 'package:dualmate/schedule/service/rapla/rapla_schedule_source.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:dualmate/schedule/data/timetable_repository.dart';
import 'package:dualmate/schedule/model/pending_timetable_rename.dart';
import 'package:dualmate/schedule/model/timetable_configuration.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/service/combined_schedule_source.dart';
import 'package:mutex/mutex.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/dualis/model/credentials.dart';
import 'package:dualmate/dualis/service/dualis_scraper.dart';
import 'package:dualmate/dualis/service/fake_account_dualis_scraper_decorator.dart';

typedef OnDidChangeScheduleSource = void Function(
  ScheduleSource newSource,
  bool setupSuccess,
);

///
/// The ScheduleSourceProvider manages the ScheduleSource which is used by the
/// app. It provides functionality to hot swap the ScheduleSource implementation
/// while the app is running.
///
class ScheduleSourceProvider {
  final bool _appRunningInBackground;
  final PreferencesProvider _preferencesProvider;

  ScheduleSource _currentScheduleSource = InvalidScheduleSource();
  ScheduleSource? _performanceFixtureSource;
  ScheduleSourceType _currentScheduleSourceType = ScheduleSourceType.None;
  String _currentSourceIdentity = ScheduleSourceIdentity.none;
  int _sourceGeneration = 0;
  int _configurationRevision = 0;
  int get configurationRevision => _configurationRevision;
  final Mutex _configurationMutex = Mutex();
  final TimetableRepository _timetableRepository;
  List<TimetableConfiguration> timetables = const [];
  List<String> get activeSourceIdentities =>
      timetables.map((s) => s.id).toList();

  /// The URL or account of the first configured timetable of [type].
  Future<String> configuredValue(ScheduleSourceType type) async =>
      (await loadTimetables()).sources
          .where((source) => source.type == type)
          .firstOrNull
          ?.value ??
      '';
  String identityForEntry(ScheduleEntry entry) => entry.sourceIdentity.isEmpty
      ? currentSourceIdentity
      : entry.sourceIdentity;

  ScheduleSource get currentScheduleSource => _currentScheduleSource;
  ScheduleSourceType get currentScheduleSourceType =>
      _currentScheduleSourceType;
  String get currentSourceIdentity => _currentSourceIdentity;
  int get sourceGeneration => _sourceGeneration;

  List<OnDidChangeScheduleSource> _onDidChangeScheduleSourceCallbacks = [];

  ScheduleSourceProvider(
    this._preferencesProvider,
    this._appRunningInBackground,
    this._timetableRepository,
  );

  /// The persisted configuration, also before [setupScheduleSource] ran.
  Future<TimetableSnapshot> loadTimetables() =>
      _timetableRepository.loadSnapshot();

  Future<bool> setupScheduleSource() =>
      _configurationMutex.protect(_setupScheduleSourceLocked);

  Future<bool> _setupScheduleSourceLocked() async {
    final snapshot = await _timetableRepository.loadSnapshot();
    final sources = <String, ScheduleSource>{};
    for (final config in snapshot.sources) {
      sources[config.id] = await createSource(config);
    }
    if (_configurationRevision != snapshot.revision) _sourceGeneration++;
    _configurationRevision = snapshot.revision;
    timetables = snapshot.sources;
    _currentScheduleSource =
        sources.isEmpty ||
            sources.values.any((source) => source is InvalidScheduleSource)
        ? InvalidScheduleSource()
        : _performanceFixtureSource ?? CombinedScheduleSource(sources);
    _currentScheduleSourceType = timetables.isEmpty
        ? ScheduleSourceType.None
        : timetables.first.type;
    final identity = timetables.isEmpty
        ? ScheduleSourceIdentity.none
        : timetables.first.id;
    if (_currentSourceIdentity != identity) {
      _sourceGeneration++;
    }
    _currentSourceIdentity = identity;
    fireScheduleSourceChanged();
    return didSetupCorrectly();
  }

  Future<ScheduleSource> _dualisScheduleSource({
    Credentials? credentials,
  }) async {
    // Draft credentials must never change the active timetable's session.
    final scraper = FakeAccountDualisScraperDecorator(DualisScraper());
    final dualis = DualisScheduleSource(scraper);
    credentials ??= await _preferencesProvider.loadDualisCredentials();

    if (credentials.allFieldsFilled()) {
      await dualis.setLoginCredentials(credentials);
      return ErrorReportScheduleSourceDecorator(dualis);
    } else {
      return InvalidScheduleSource();
    }
  }

  Future<ScheduleSource> _scheduleSourceFromIcalUrl(String url) async {
    var ical = IcalScheduleSource();
    ical.setIcalUrl(url);

    if (ical.canQuery()) {
      ScheduleSource source = ErrorReportScheduleSourceDecorator(ical);

      if (!_appRunningInBackground) {
        source = IsolateScheduleSourceDecorator(source);
      }
      return source;
    }

    return InvalidScheduleSource();
  }

  bool wouldChangeTo(ScheduleSourceType type, String configuredValue) {
    final String nextIdentity;
    if (type == ScheduleSourceType.None || configuredValue.trim().isEmpty) {
      nextIdentity = ScheduleSourceIdentity.none;
    } else {
      nextIdentity = ScheduleSourceIdentity.create(type, configuredValue);
    }
    return nextIdentity != _currentSourceIdentity;
  }

  Future<void> setupForRapla(String url) async {
    await _replacePrimary(ScheduleSourceType.Rapla, url);
    await analytics.setUserProperty(name: "schedule_source", value: "Rapla");
  }

  Future<void> setupForDualis() async {
    final username =
        (await _preferencesProvider.loadDualisCredentials()).username;
    await _replacePrimary(ScheduleSourceType.Dualis, username);
    await analytics.setUserProperty(name: "schedule_source", value: "Dualis");
  }

  Future<void> setupForIcal(String url) async {
    await _replacePrimary(ScheduleSourceType.Ical, url);
    await analytics.setUserProperty(name: "schedule_source", value: "Ical");
  }

  Future<void> setupWithoutSchedule() => saveTimetables([]);

  bool didSetupCorrectly() {
    return !(_currentScheduleSource is InvalidScheduleSource);
  }

  Future<ScheduleSource> createSource(
    TimetableConfiguration config, {
    Credentials? dualisCredentials,
  }) async {
    if (config.type == ScheduleSourceType.Dualis)
      return _dualisScheduleSource(credentials: dualisCredentials);
    if (config.type == ScheduleSourceType.Rapla) {
      if (!RaplaScheduleSource.isValidUrl(config.value))
        return InvalidScheduleSource();
      final rapla = RaplaScheduleSource()..setEndpointUrl(config.value);
      ScheduleSource source = ErrorReportScheduleSourceDecorator(rapla);
      return _appRunningInBackground
          ? source
          : IsolateScheduleSourceDecorator(source);
    }
    return _scheduleSourceFromIcalUrl(config.value);
  }

  Future<bool> setModuleIncluded(ScheduleEntry entry, bool included) async {
    final changed = await _configurationMutex.protect(() async {
      final sources = await _timetableRepository.load();
      final target = _sourceForEntry(sources, entry);
      if (target == null || target.includes(entry.title) == included) {
        return false;
      }
      await _persistTimetablesLocked([
        for (final source in sources)
          source.id == target.id
              ? source.withModule(entry.title, included)
              : source,
      ]);
      await _setupScheduleSourceLocked();
      return true;
    });
    return changed;
  }

  Future<void> acceptPendingRename(PendingTimetableRename rename) =>
      _configurationMutex.protect(() async {
        _sourceGeneration++;
        await _timetableRepository.acceptPendingRename(rename);
        await _setupScheduleSourceLocked();
      });

  Future<void> dismissPendingRename(PendingTimetableRename rename) =>
      _timetableRepository.dismissPendingRename(rename);

  Future<void> revertAutoKeptRenames(
    List<AutoAppliedTimetableRename> renames,
  ) => _configurationMutex.protect(() async {
    if (renames.isEmpty) return;
    _sourceGeneration++;
    await _timetableRepository.revertAutoKeptRenames(renames);
    await _setupScheduleSourceLocked();
  });

  /// Refreshes the in-memory timetable snapshot while the caller already holds
  /// [_configurationMutex] via [withConfiguration].
  Future<void> reloadTimetablesInsideConfiguration() async {
    timetables = await _timetableRepository.load();
  }

  TimetableConfiguration? _sourceForEntry(
    List<TimetableConfiguration> sources,
    ScheduleEntry entry,
  ) {
    for (final source in sources) {
      if (source.id == entry.sourceIdentity) return source;
    }
    if (entry.sourceIdentity.isEmpty && sources.isNotEmpty) {
      return sources.first;
    }
    return null;
  }

  Future<void> saveTimetables(
    List<TimetableConfiguration> configurations, {
    Credentials? dualisCredentials,
    List<ScheduleEntry> seedEntries = const [],
  }) async {
    await _configurationMutex.protect(() async {
      await _persistTimetablesLocked(
        configurations,
        dualisCredentials: dualisCredentials,
        seedEntries: seedEntries,
      );
      await _setupScheduleSourceLocked();
    });
  }

  Future<void> _persistTimetablesLocked(
    List<TimetableConfiguration> configurations, {
    Credentials? dualisCredentials,
    List<ScheduleEntry> seedEntries = const [],
  }) async {
    _sourceGeneration++;
    final previousCredentials = dualisCredentials == null
        ? null
        : await _preferencesProvider.loadDualisCredentials();
    try {
      if (dualisCredentials != null) {
        await _preferencesProvider.storeDualisCredentials(dualisCredentials);
      }
      await _timetableRepository.save(configurations, seedEntries: seedEntries);
    } catch (_) {
      if (previousCredentials != null) {
        await _preferencesProvider.storeDualisCredentials(previousCredentials);
      }
      rethrow;
    }
  }

  Future<T> withConfiguration<T>(int generation, Future<T> Function() action) =>
      _configurationMutex.protect(() async {
        if (generation != sourceGeneration) throw OperationCancelledException();
        return await action();
      });

  /// Saving a new primary drops the previous primary's entries and coverage.
  Future<void> _replacePrimary(ScheduleSourceType type, String value) =>
      _configurationMutex.protect(() async {
        final existing = await _timetableRepository.load();
        final id = ScheduleSourceIdentity.create(type, value);
        if (existing.firstOrNull?.id != id) {
          final primary =
              existing.where((source) => source.id == id).firstOrNull ??
              TimetableConfiguration(
                id: id,
                label: TimetableRepository.labelFor(type, value),
                type: type,
                value: value,
                includeAll: true,
              );
          await _persistTimetablesLocked([
            primary,
            ...existing.skip(1).where((s) => s.id != id),
          ]);
        }
        await _setupScheduleSourceLocked();
      });

  /// Replaces a validated configured source only for the opt-in performance
  /// fixture. Production setup continues to use [setupScheduleSource].
  void usePerformanceFixtureSource(ScheduleSource source) {
    _performanceFixtureSource = source;
    _currentScheduleSource = source;
    _onDidChangeScheduleSourceCallbacks.forEach((element) {
      element(source, true);
    });
  }

  void addDidChangeScheduleSourceCallback(OnDidChangeScheduleSource callback) {
    _onDidChangeScheduleSourceCallbacks.add(callback);
  }

  void removeDidChangeScheduleSourceCallback(
    OnDidChangeScheduleSource callback,
  ) {
    _onDidChangeScheduleSourceCallbacks.remove(callback);
  }

  /// Replaying onboarding starts from an empty cache.
  Future<void> clearScheduleCache() => _configurationMutex.protect(() async {
    await _timetableRepository.clearSchedule();
    await _setupScheduleSourceLocked();
  });

  void fireScheduleSourceChanged() {
    _onDidChangeScheduleSourceCallbacks.forEach((element) {
      element(currentScheduleSource, didSetupCorrectly());
    });
  }
}
