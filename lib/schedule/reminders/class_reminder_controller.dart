import 'dart:async';

import 'package:dualmate/schedule/business/schedule_source_identity.dart';
import 'package:dualmate/common/logging/app_diagnostics.dart';
import 'package:dualmate/common/logging/performance_telemetry.dart';
import 'package:dualmate/common/ui/notification_api.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/reminders/canonical_class_name.dart';
import 'package:dualmate/schedule/reminders/class_reminder.dart';
import 'package:dualmate/schedule/reminders/class_reminder_coordinator.dart';
import 'package:dualmate/schedule/reminders/class_reminder_repository.dart';
import 'package:dualmate/schedule/reminders/class_reminder_scheduler.dart';
import 'package:dualmate/schedule/reminders/reminder_sync_queue.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:flutter/foundation.dart';

enum ReminderActivationResult { active, permissionsRequired, ignoredPastEvent }

class ClassReminderController extends ChangeNotifier {
  static const Duration upcomingWindow = Duration(days: 14);
  static const Duration resumeCleanupStaleness = Duration(hours: 6);
  static const Duration missedReminderGracePeriod = Duration(minutes: 10);

  final ClassReminderRepository _repository;
  final ScheduleProvider _scheduleProvider;
  final ScheduleSourceProvider _sourceProvider;
  final ClassReminderCoordinator _coordinator;
  final ClassReminderScheduler _scheduler;
  final NotificationApi? Function() _notificationApi;
  final DateTime Function() _now;
  late final ReminderSyncQueue _queue;

  List<ClassReminderRule> _rules = const [];
  Map<String, ClassReminderRule> _recurringRulesByTitle = const {};
  Map<String, ClassReminderRule> _oneTimeRulesByOccurrence = const {};
  bool _permissionsGranted = false;
  bool _permissionStateKnown = false;
  bool _hasLikelyMissedReminder = false;
  bool _initialized = false;
  Future<void>? _initializationFuture;
  Future<void>? _permissionRefreshFuture;
  int _reloadRevision = 0;
  Future<void> _sourceChangeFuture = Future<void>.value();
  DateTime? _lastCleanup;
  String _activeSourceIdentity = ScheduleSourceIdentity.none;
  Set<String> _knownSourceIdentities = {};

  ClassReminderController({
    required ClassReminderRepository repository,
    required ScheduleProvider scheduleProvider,
    required ScheduleSourceProvider sourceProvider,
    required ClassReminderScheduler scheduler,
    required NotificationApi? Function() notificationApi,
    ReminderCapacity? capacity,
    DateTime Function()? now,
  }) : _repository = repository,
       _scheduleProvider = scheduleProvider,
       _sourceProvider = sourceProvider,
       _scheduler = scheduler,
       _coordinator = ClassReminderCoordinator(
         repository: repository,
         capacity: capacity,
         scheduler: scheduler,
         now: now,
       ),
       _notificationApi = notificationApi,
       _now = now ?? DateTime.now {
    _queue = ReminderSyncQueue(
      reconcile: _processRequest,
      currentGeneration: () => _sourceProvider.sourceGeneration,
      onError: _reportQueueFailure,
    );
    _scheduleProvider.addScheduleUpdatedCallback(_scheduleUpdated);
    _sourceProvider.addDidChangeScheduleSourceCallback(_sourceChanged);
  }

  bool get hasReminders => _rules.isNotEmpty;
  bool get permissionsGranted => _permissionsGranted;
  bool get permissionStateKnown => _permissionStateKnown;
  bool get isInitialized => _initialized;
  bool get remindersPaused =>
      hasReminders && _permissionStateKnown && !_permissionsGranted;
  bool get hasLikelyMissedReminder => _hasLikelyMissedReminder;
  ReminderSyncQueue get queue => _queue;

  Future<void> initialize() {
    if (_initialized) return Future<void>.value();
    return _initializationFuture ??= _initializeWithRetry();
  }

  Future<void> _initializeWithRetry() async {
    try {
      await _initialize();
    } catch (_) {
      _initializationFuture = null;
      rethrow;
    }
  }

  Future<void> _initialize() async {
    final identities = await _configuredSourceIdentities();
    final obsolete = (await _repository.loadSourceIdentities()).difference(
      identities.toSet(),
    );
    for (final identity in obsolete) {
      await _pauseSource(identity);
      await _repository.clearSource(identity);
    }
    await _reloadRules(sourceIdentities: identities);
    await refreshPermissionState(scheduleWhenRestored: false);
    await _detectLikelyMissedReminders();
    await _cleanupIfNeeded(force: true);
    if (hasReminders && permissionsGranted) {
      await reconcileUpcoming(waitForCompletion: true);
    } else if (remindersPaused) {
      await _pauseKnownSources();
    }
    _initialized = true;
    notifyListeners();
  }

  Future<void> onAppResumed() async {
    if (!_initialized) {
      await initialize();
      return;
    }
    final permissionsWereGranted = _permissionsGranted;
    await _reloadRules();
    await refreshPermissionState(scheduleWhenRestored: false);
    await _detectLikelyMissedReminders();
    await _cleanupIfNeeded();
    if (!permissionsWereGranted && permissionsGranted && hasReminders) {
      await reconcileUpcoming(waitForCompletion: false);
    }
  }

  Future<void> refreshPermissionState({bool scheduleWhenRestored = true}) {
    return _permissionRefreshFuture ??= _refreshPermissionState(
      scheduleWhenRestored: scheduleWhenRestored,
    ).whenComplete(() => _permissionRefreshFuture = null);
  }

  Future<void> _refreshPermissionState({
    required bool scheduleWhenRestored,
  }) async {
    final previous = _permissionsGranted;
    final wasKnown = _permissionStateKnown;
    final api = _notificationApi();
    if (api == null) return;
    try {
      final results = await Future.wait([
        api.areNotificationsEnabled(),
        api.areClassRemindersEnabled(),
        api.canScheduleExactNotifications(),
      ]);
      _permissionsGranted = results.every((granted) => granted);
    } catch (error, trace) {
      _permissionsGranted = false;
      _permissionStateKnown = true;
      await _reportQueueFailure(error, trace);
    }
    _permissionStateKnown = true;
    if (!wasKnown || previous != _permissionsGranted) notifyListeners();
    if (_permissionsGranted == false &&
        hasReminders &&
        (!wasKnown || previous != _permissionsGranted)) {
      await _pauseKnownSources();
    }
    if (scheduleWhenRestored &&
        !previous &&
        _permissionsGranted &&
        hasReminders) {
      await reconcileUpcoming(waitForCompletion: false);
    }
  }

  Future<void> openReliablePermissionSettings() async {
    final api = _notificationApi();
    if (api == null) return;
    try {
      if (!await api.areNotificationsEnabled()) {
        await api.requestRuntimePermission();
        return;
      }
      if (!await api.areClassRemindersEnabled()) {
        await api.openClassReminderSettings();
        return;
      }
      if (!await api.canScheduleExactNotifications()) {
        await api.requestExactAlarmPermission();
      }
    } finally {
      await refreshPermissionState();
    }
  }

  void dismissLikelyMissedReminder() {
    if (!_hasLikelyMissedReminder) return;
    _hasLikelyMissedReminder = false;
    notifyListeners();
  }

  Future<void> openBatterySettingsForMissedReminder() async {
    final api = _notificationApi();
    if (api == null) return;
    final opened = await api.openClassReminderBatterySettings();
    if (opened) dismissLikelyMissedReminder();
  }

  ClassReminderRule? ruleFor(ScheduleEntry entry) {
    final key = _ruleKey(
      _sourceProvider.identityForEntry(entry),
      CanonicalClassName.fromTitle(entry.title),
    );
    return _oneTimeRulesByOccurrence[_occurrenceRuleKey(key, entry.start)] ??
        _recurringRulesByTitle[key];
  }

  Future<ReminderActivationResult> saveReminder({
    required ScheduleEntry entry,
    required Duration offset,
    required ClassReminderScope scope,
  }) async {
    if (!entry.start.isAfter(_now())) {
      return ReminderActivationResult.ignoredPastEvent;
    }
    await refreshPermissionState(scheduleWhenRestored: false);
    if (!_permissionsGranted)
      return ReminderActivationResult.permissionsRequired;

    final canonical = CanonicalClassName.fromTitle(entry.title);
    final sourceIdentity = _sourceProvider.identityForEntry(entry);
    final oneTime = scope == ClassReminderScope.oneTime;
    final obsoleteRuleIds = _applicableRuleIds(
      entry,
      canonical: canonical,
      sourceIdentity: sourceIdentity,
    );
    final rule = ClassReminderRule(
      id: ClassReminderIdentity.ruleId(
        scope: scope,
        canonicalTitle: canonical,
        sourceIdentity: sourceIdentity,
        occurrenceStart: oneTime ? entry.start : null,
      ),
      scope: scope,
      canonicalTitle: canonical,
      offset: offset,
      sourceIdentity: sourceIdentity,
      occurrenceStart: oneTime ? entry.start : null,
      occurrenceEnd: oneTime ? entry.end : null,
    );
    await _repository.applyRuleChanges(
      upserts: [rule],
      removedRuleIds: obsoleteRuleIds.where((id) => id != rule.id).toList(),
    );
    await _reloadRules();
    await reconcileUpcoming(waitForCompletion: false);
    return ReminderActivationResult.active;
  }

  Future<void> removeReminder(ScheduleEntry entry) async {
    final ruleIds = _applicableRuleIds(
      entry,
      canonical: CanonicalClassName.fromTitle(entry.title),
      sourceIdentity: _sourceProvider.identityForEntry(entry),
    );
    await _repository.applyRuleChanges(
      upserts: const [],
      removedRuleIds: ruleIds,
    );
    await _reloadRules();
    await reconcileUpcoming(waitForCompletion: false);
  }

  Future<void> waitForSourceChange() => _sourceChangeFuture;

  Future<void> reconcileUpcoming({required bool waitForCompletion}) async {
    final now = _now();
    final end = now.add(upcomingWindow);
    final schedule = await _scheduleProvider.getCachedSchedule(now, end);
    _enqueue(schedule, now, end);
    if (waitForCompletion) await _queue.drain();
  }

  Future<void> _scheduleUpdated(
    Schedule schedule,
    DateTime start,
    DateTime end,
  ) async {
    if (!hasReminders) return;
    _enqueue(schedule, start, end);
  }

  void _sourceChanged(ScheduleSource _, bool setupSuccess) {
    _sourceChangeFuture = () async {
      final removed = _knownSourceIdentities.difference(
        _sourceProvider.activeSourceIdentities.toSet(),
      );
      for (final previousIdentity in removed) {
        await _queue.runSerialized(() async {
          await _pauseSource(previousIdentity);
          await _repository.clearSource(previousIdentity);
        });
      }
      await _reloadRules();
      if (hasReminders && permissionsGranted) {
        await reconcileUpcoming(waitForCompletion: false);
      }
    }();
    unawaited(
      _sourceChangeFuture.catchError((Object error, StackTrace trace) async {
        await _reportQueueFailure(error, trace);
      }),
    );
  }

  void _enqueue(Schedule schedule, DateTime start, DateTime end) {
    for (final identity in _sourceProvider.activeSourceIdentities) {
      _queue.enqueue(
        ReminderSyncRequest(
          schedule: schedule.copyWith(
            entries: schedule.entries
                .where(
                  (entry) =>
                      _sourceProvider.identityForEntry(entry) == identity,
                )
                .toList(),
          ),
          start: start,
          end: end,
          sourceIdentity: identity,
          sourceGeneration: _sourceProvider.sourceGeneration,
        ),
      );
    }
  }

  Future<void> _processRequest(ReminderSyncRequest request) async {
    await refreshPermissionState(scheduleWhenRestored: false);
    if (!_permissionStateKnown) return;
    if (!_permissionsGranted) {
      await _coordinator.pauseWindow(
        start: request.start,
        end: request.end,
        sourceIdentity: request.sourceIdentity,
      );
      return;
    }

    final queueWait = _now().difference(request.enqueuedAt);
    await PerformanceTelemetry.instance.measureTask(
      'schedule.reminders.reconcile',
      args: {
        'windowStart': calendarDayKey(request.start),
        'windowEnd': calendarDayKey(request.end),
        'queueWaitMs': queueWait.inMilliseconds,
        'coalescedRequestCount': request.coalescedRequestCount,
      },
      action: (task) async {
        final pending = await _scheduleProvider.loadPendingRenames();
        final protectedTitles = {
          for (final rename in pending)
            if (rename.sourceIdentity == request.sourceIdentity)
              CanonicalClassName.fromTitle(rename.oldTitle),
        };
        final result = await _coordinator.reconcile(
          schedule: request.schedule,
          start: request.start,
          end: request.end,
          sourceIdentity: request.sourceIdentity,
          protectedCanonicalTitles: protectedTitles,
        );
        task.setData('scheduleEntriesExamined', result.scheduleEntriesExamined);
        task.setData('reminderRulesLoaded', result.reminderRulesLoaded);
        task.setData('manifestRowsLoaded', result.manifestRowsLoaded);
        task.setData('alarmsScheduled', result.alarmsScheduled);
        task.setData('alarmsCancelled', result.alarmsCancelled);
        task.setData('expiredRowsDeleted', result.expiredRowsDeleted);
      },
    );
    await _reloadRules();
  }

  List<String> _applicableRuleIds(
    ScheduleEntry entry, {
    required String canonical,
    required String sourceIdentity,
  }) {
    final applicable = _rules.where(
      (rule) =>
          rule.canonicalTitle == canonical &&
          rule.sourceIdentity == sourceIdentity &&
          (rule.scope == ClassReminderScope.recurring ||
              rule.occurrenceStart == entry.start),
    );
    return applicable.map((rule) => rule.id).toList(growable: false);
  }

  Future<List<String>> _configuredSourceIdentities() async =>
      (await _sourceProvider.loadTimetables()).sources
          .map((source) => source.id)
          .toList();

  Future<void> _reloadRules({List<String>? sourceIdentities}) async {
    final revision = ++_reloadRevision;
    final sourceIdentity = _sourceProvider.currentSourceIdentity;
    final identities = sourceIdentities ?? await _configuredSourceIdentities();
    final rules = <ClassReminderRule>[];
    for (final id in identities) {
      rules.addAll(
        await _repository.loadRelevantRules(sourceIdentity: id, now: _now()),
      );
    }
    if (revision != _reloadRevision ||
        sourceIdentity != _sourceProvider.currentSourceIdentity) {
      return;
    }
    final sortedRules = List<ClassReminderRule>.from(rules)
      ..sort((left, right) => left.id.compareTo(right.id));
    final didChange =
        _activeSourceIdentity != sourceIdentity ||
        !_sameRules(_rules, sortedRules);
    _activeSourceIdentity = sourceIdentity;
    _knownSourceIdentities = identities.toSet();
    _rules = sortedRules;
    _rebuildRuleIndexes();
    if (didChange) notifyListeners();
  }

  void _rebuildRuleIndexes() {
    _recurringRulesByTitle = {
      for (final rule in _rules)
        if (rule.scope == ClassReminderScope.recurring)
          _ruleKey(rule.sourceIdentity, rule.canonicalTitle): rule,
    };
    _oneTimeRulesByOccurrence = {
      for (final rule in _rules)
        if (rule.scope == ClassReminderScope.oneTime &&
            rule.occurrenceStart != null)
          _occurrenceRuleKey(
            _ruleKey(rule.sourceIdentity, rule.canonicalTitle),
            rule.occurrenceStart!,
          ): rule,
    };
  }

  String _ruleKey(String sourceIdentity, String canonicalTitle) =>
      '$sourceIdentity|$canonicalTitle';

  String _occurrenceRuleKey(String ruleKey, DateTime start) =>
      '$ruleKey|${start.toUtc().millisecondsSinceEpoch}';

  bool _sameRules(
    List<ClassReminderRule> previous,
    List<ClassReminderRule> next,
  ) {
    if (previous.length != next.length) return false;
    for (var index = 0; index < previous.length; index++) {
      final left = previous[index];
      final right = next[index];
      if (left.id != right.id ||
          left.scope != right.scope ||
          left.canonicalTitle != right.canonicalTitle ||
          left.offset != right.offset ||
          left.sourceIdentity != right.sourceIdentity ||
          left.occurrenceStart != right.occurrenceStart ||
          left.occurrenceEnd != right.occurrenceEnd) {
        return false;
      }
    }
    return true;
  }

  Future<void> _pauseKnownSources() async {
    for (final id in _knownSourceIdentities) {
      await _pauseSource(id);
    }
  }

  Future<void> _pauseSource(String sourceIdentity) async {
    if (sourceIdentity == ScheduleSourceIdentity.none) return;
    final manifest = await _repository.loadManifestForSource(sourceIdentity);
    for (final row in manifest) {
      await _scheduler.cancel(row.notificationId);
    }
    if (manifest.isNotEmpty) {
      await _repository.applyManifestChanges(
        upserts: const [],
        removals: manifest,
      );
    }
  }

  Future<void> _cleanupIfNeeded({bool force = false}) async {
    final now = _now();
    if (!force &&
        _lastCleanup != null &&
        now.difference(_lastCleanup!) < resumeCleanupStaleness) {
      return;
    }
    try {
      await _repository.deleteExpired(now);
      _lastCleanup = now;
    } catch (error, trace) {
      await _reportQueueFailure(error, trace);
    }
  }

  Future<void> _detectLikelyMissedReminders() async {
    if (!_permissionStateKnown || !_permissionsGranted) return;
    final sourceIdentity = _sourceProvider.currentSourceIdentity;
    if (sourceIdentity == ScheduleSourceIdentity.none) return;
    final api = _notificationApi();
    if (api == null) return;

    try {
      final cutoff = _now().subtract(missedReminderGracePeriod);
      final manifest = <ScheduledClassNotification>[];
      for (final id in _sourceProvider.activeSourceIdentities) {
        manifest.addAll(await _repository.loadManifestForSource(id));
      }
      final overdue = manifest
          .where((row) => !row.scheduledTime.isAfter(cutoff))
          .toList(growable: false);
      if (overdue.isEmpty) return;

      final pendingIds = await api.pendingNotificationIds();
      final missed = overdue
          .where((row) => pendingIds.contains(row.notificationId))
          .toList(growable: false);
      if (missed.isEmpty) return;

      for (final row in missed) {
        await _scheduler.cancel(row.notificationId);
      }
      await _repository.applyManifestChanges(
        upserts: const [],
        removals: missed,
      );
      if (!_hasLikelyMissedReminder) {
        _hasLikelyMissedReminder = true;
        notifyListeners();
      }
    } catch (error, trace) {
      await _reportQueueFailure(error, trace);
    }
  }

  Future<void> _reportQueueFailure(Object error, StackTrace trace) {
    return AppDiagnostics.instance.reportCaughtException(
      error,
      trace,
      message: 'Class reminder reconciliation failed',
      tags: {'feature': 'class_reminders'},
    );
  }

  @override
  void dispose() {
    _scheduleProvider.removeScheduleUpdatedCallback(_scheduleUpdated);
    _sourceProvider.removeDidChangeScheduleSourceCallback(_sourceChanged);
    super.dispose();
  }
}

// A configuration change can still be reloading the rules when the student
// confirms a change to reminders. Wait before mutating or scheduling them.
extension TimetableReminderUpdates on ClassReminderController {
  Future<void> reconcileAfterSourceChange({ScheduleEntry? removeFor}) async {
    await waitForSourceChange();
    if (removeFor != null) {
      await removeReminder(removeFor);
      await queue.drain();
    } else {
      await reconcileUpcoming(waitForCompletion: true);
    }
  }
}
