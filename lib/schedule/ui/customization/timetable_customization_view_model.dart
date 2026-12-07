import 'package:flutter/foundation.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/data/timetable_repository.dart';
import 'package:dualmate/schedule/model/timetable_configuration.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/service/schedule_prettifier.dart';
import 'package:dualmate/schedule/reminders/class_reminder_controller.dart';
import 'package:dualmate/native/widget/widget_helper.dart';
import 'package:dualmate/common/ui/notification_api.dart';
import 'package:dualmate/dualis/model/credentials.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';

class TimetableCustomizationViewModel extends ChangeNotifier {
  final TimetableRepository repository;
  final ScheduleSourceProvider sourceProvider;
  final ClassReminderController? reminders;
  final WidgetHelper? widgets;
  final NotificationApi? notifications;
  List<TimetableConfiguration> sources = [];
  Map<String, List<String>> modules = {};
  Map<String, Set<String>> activeModules = {};
  final Map<String, Schedule> _previews = {};
  final CancellationToken _token = CancellationToken();
  Credentials _savedDualisCredentials = Credentials('', '');
  Credentials? _draftDualisCredentials;
  Credentials get dualisCredentials =>
      _draftDualisCredentials ?? _savedDualisCredentials;
  bool loading = true;
  bool saving = false;
  bool dirty = false;
  TimetableConfiguration? loadingTimetable;
  bool get loadingSource => loadingTimetable != null;
  bool loadFailed = false;
  bool _disposed = false;

  TimetableCustomizationViewModel({
    required this.repository,
    required this.sourceProvider,
    this.reminders,
    this.widgets,
    this.notifications,
  });

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    loading = true;
    loadFailed = false;
    _notify();
    try {
      sources = await repository.load();
      modules = await repository.moduleNames();
      activeModules = {
        for (final source in sources)
          source.id: Set<String>.from(modules[source.id] ?? const []),
      };
      _savedDualisCredentials = await repository.preferences
          .loadDualisCredentials();
      for (final source in sources) {
        modules[source.id] = {
          ...?modules[source.id],
          ...source.exceptions,
        }.toList()..sort();
      }
    } catch (_) {
      loadFailed = true;
    }
    loading = false;
    _notify();
  }

  bool isModuleInSchedule(String sourceId, String title) {
    final active = activeModules[sourceId];
    if (active == null) return true;
    return active.contains(title);
  }

  void toggle(TimetableConfiguration source, String title, bool selected) {
    _updateSelection({
      source.id,
    }, (timetable) => timetable.withModule(title, selected));
  }

  List<TimetableConfiguration> get sourcesWithoutSelectedClasses =>
      sources.where(_hasNoSelectedClasses).toList();

  bool _hasNoSelectedClasses(TimetableConfiguration source) {
    if (!source.includeAll) return source.exceptions.isEmpty;
    final knownClasses = modules[source.id];
    return knownClasses != null &&
        knownClasses.isNotEmpty &&
        !knownClasses.any(source.includes);
  }

  void includeAllClasses(Iterable<TimetableConfiguration> timetables) {
    _updateSelection(
      timetables.map((source) => source.id).toSet(),
      (timetable) => timetable.includingAllModules(),
    );
  }

  void _updateSelection(
    Set<String> ids,
    TimetableConfiguration Function(TimetableConfiguration) update,
  ) {
    if (saving || loadingSource) return;
    sources = sources
        .map((source) => ids.contains(source.id) ? update(source) : source)
        .toList();
    dirty = true;
    _notify();
  }

  void remove(TimetableConfiguration source) {
    if (saving || loadingSource) return;
    sources = sources.where((s) => s.id != source.id).toList();
    _discardUnusedCredentials();
    _previews.remove(source.id);
    dirty = true;
    _notify();
  }

  Future<void> refreshModules(
    TimetableConfiguration source, {
    Credentials? credentials,
  }) async {
    final remote = await sourceProvider.createSource(
      source,
      dualisCredentials: source.type == ScheduleSourceType.Dualis
          ? credentials ?? _draftDualisCredentials
          : null,
    );
    final now = DateTime.now();
    var result = (await remote.querySchedule(
      now.subtract(const Duration(days: 14)),
      now.add(const Duration(days: 90)),
      _token,
    )).schedule;
    if (await repository.preferences.getPrettifySchedule())
      result = SchedulePrettifier().prettifySchedule(result);
    result = result.copyWith(
      entries: result.entries
          .map((e) => e.copyWith(sourceIdentity: source.id))
          .toList(),
    );
    _token.throwIfCancelled();
    _previews[source.id] = result;
    activeModules[source.id] = result.entries.map((e) => e.title).toSet();
    final current = sources.firstWhere(
      (s) => s.id == source.id,
      orElse: () => source,
    );
    modules[source.id] = {
      ...activeModules[source.id]!,
      ...current.exceptions,
    }.toList()..sort();
    _notify();
  }

  Future<void> put(
    TimetableConfiguration source, {
    String? replacingId,
    Credentials? dualisCredentials,
  }) async {
    loadingTimetable = source;
    _notify();
    try {
      if (sources.any((s) => s.id == source.id && s.id != replacingId))
        throw ArgumentError('duplicate');
      final sameEndpoint = replacingId == source.id;
      final changedCredentials =
          dualisCredentials != null &&
          (dualisCredentials.username != this.dualisCredentials.username ||
              dualisCredentials.password != this.dualisCredentials.password);
      if (!sameEndpoint || changedCredentials) {
        await refreshModules(source, credentials: dualisCredentials);
      }
      if (replacingId == null) {
        sources = [...sources, source];
      } else {
        sources = sources.map((s) => s.id == replacingId ? source : s).toList();
      }
      if (source.type == ScheduleSourceType.Dualis &&
          dualisCredentials != null) {
        _draftDualisCredentials = dualisCredentials;
      }
      _discardUnusedCredentials();
      dirty = true;
      _notify();
    } finally {
      loadingTimetable = null;
      _notify();
    }
  }

  void _discardUnusedCredentials() {
    if (!sources.any((s) => s.type == ScheduleSourceType.Dualis)) {
      _draftDualisCredentials = null;
    }
  }

  Future<void> save() async {
    saving = true;
    _notify();
    try {
      await sourceProvider.saveTimetables(
        sources,
        dualisCredentials: _draftDualisCredentials,
        seedEntries: _previews.values
            .expand((preview) => preview.entries)
            .toList(),
      );
      _savedDualisCredentials = dualisCredentials;
      _draftDualisCredentials = null;
      _previews.clear();
      await notifications?.cancelScheduleInformationNotifications();
      await reminders?.waitForSourceChange();
      await reminders?.reconcileUpcoming(waitForCompletion: true);
      await widgets?.requestWidgetRefresh();
      dirty = false;
    } finally {
      saving = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _token.cancel();
    super.dispose();
  }
}
