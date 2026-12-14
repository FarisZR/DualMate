import 'dart:async';

import 'package:dualmate/common/appstart/notification_schedule_changed_initialize.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/ui/notification_api.dart';
import 'package:dualmate/schedule/business/schedule_diff_calculator.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:kiwi/kiwi.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    KiwiContainer().clear();
  });

  tearDown(() {
    KiwiContainer().clear();
  });

  test(
    'schedule change notification does not require localization in Kiwi',
    () async {
      final (:scheduleProvider, :notificationApi) =
          _setupRecordingNotification();

      await scheduleProvider.emitScheduleChanged(_addedClassDiff());

      expect(notificationApi.titles, isNotEmpty);
      expect(notificationApi.messages.single, contains('Mathematics'));
    },
  );

  test(
    'schedule change notification waits for notification dispatch',
    () async {
      final notificationApi = _BlockingNotificationApi();
      final scheduleProvider = _registerNotificationDependencies(
        notificationApi: notificationApi,
      );

      var callbackCompleted = false;
      final callbackFuture = scheduleProvider
          .emitScheduleChanged(_addedClassDiff())
          .then((_) => callbackCompleted = true);

      await Future<void>.delayed(Duration.zero);

      expect(notificationApi.callCount, 1);
      expect(callbackCompleted, isFalse);

      notificationApi.completePendingNotification();
      await callbackFuture;

      expect(callbackCompleted, isTrue);
    },
  );

  test('schedule change notification suppresses far-future entries', () async {
    final (:scheduleProvider, :notificationApi) = _setupRecordingNotification();

    await scheduleProvider.emitScheduleChanged(
      _addedClassDiff(offsetFromNow: const Duration(days: 30)),
    );

    expect(notificationApi.titles, isEmpty);
    expect(notificationApi.messages, isEmpty);
  });

  test(
    'schedule change notification stays silent while app is attended',
    () async {
      final (:scheduleProvider, :notificationApi) = _setupRecordingNotification(
        isAppAttended: true,
      );

      await scheduleProvider.emitScheduleChanged(_addedClassDiff());

      expect(notificationApi.titles, isEmpty);
      expect(notificationApi.messages, isEmpty);
    },
  );

  test(
    'schedule change notification stays silent for user browsing origin',
    () async {
      final (:scheduleProvider, :notificationApi) =
          _setupRecordingNotification();

      await scheduleProvider.emitScheduleChanged(
        _addedClassDiff(),
        origin: ScheduleRefreshOrigin.userBrowsing,
      );

      expect(notificationApi.titles, isEmpty);
      expect(notificationApi.messages, isEmpty);
    },
  );

  test(
    'schedule change notification stays silent for foreground maintenance origin',
    () async {
      final (:scheduleProvider, :notificationApi) =
          _setupRecordingNotification();

      await scheduleProvider.emitScheduleChanged(
        _addedClassDiff(),
        origin: ScheduleRefreshOrigin.foregroundMaintenance,
      );

      expect(notificationApi.titles, isEmpty);
      expect(notificationApi.messages, isEmpty);
    },
  );
}

({
  _FakeScheduleProvider scheduleProvider,
  _RecordingNotificationApi notificationApi,
})
_setupRecordingNotification({bool isAppAttended = false}) {
  final notificationApi = _RecordingNotificationApi();
  final scheduleProvider = _registerNotificationDependencies(
    notificationApi: notificationApi,
    isAppAttended: isAppAttended,
  );
  return (
    scheduleProvider: scheduleProvider,
    notificationApi: notificationApi,
  );
}

_FakeScheduleProvider _registerNotificationDependencies({
  required NotificationApi notificationApi,
  bool isAppAttended = false,
}) {
  final scheduleProvider = _FakeScheduleProvider();
  final preferencesProvider = _FakePreferencesProvider()
    ..isAppAttended = isAppAttended;
  final container = KiwiContainer();

  container.registerInstance<ScheduleProvider>(scheduleProvider);
  container.registerInstance<PreferencesProvider>(preferencesProvider);
  container.registerInstance<NotificationApi>(notificationApi);

  NotificationScheduleChangedInitialize().setupNotification();
  return scheduleProvider;
}

ScheduleDiff _addedClassDiff({
  Duration offsetFromNow = const Duration(days: 1),
  String title = 'Mathematics',
}) {
  final start = DateTime.now().add(offsetFromNow);
  return ScheduleDiff(
    addedEntries: [
      ScheduleEntry(
        start: start,
        end: start.add(const Duration(hours: 1)),
        title: title,
        details: 'Lecture',
        professor: 'Prof',
        room: 'R1',
        type: ScheduleEntryType.Class,
      ),
    ],
    removedEntries: const [],
    updatedEntries: const [],
  );
}

class _FakeScheduleProvider implements ScheduleProvider {
  ScheduleEntryChangedCallback? _callback;

  @override
  void addScheduleEntryChangedCallback(ScheduleEntryChangedCallback callback) {
    _callback = callback;
  }

  Future<void> emitScheduleChanged(
    ScheduleDiff diff, {
    ScheduleRefreshOrigin origin = ScheduleRefreshOrigin.backgroundPeriodic,
  }) async {
    await _callback?.call(diff, origin);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnsupportedError('Unexpected ScheduleProvider call: $invocation');
  }
}

class _FakePreferencesProvider implements PreferencesProvider {
  bool isAppAttended = false;

  @override
  Future<bool> getNotifyAboutScheduleChanges() async => true;

  @override
  Future<bool> getIsAppAttended() async => isAppAttended;

  @override
  Future<String?> getLastUsedLanguageCode() async => 'en';

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnsupportedError('Unexpected PreferencesProvider call: $invocation');
  }
}

class _RecordingNotificationApi extends VoidNotificationApi {
  final List<String> titles = <String>[];
  final List<String> messages = <String>[];

  @override
  Future<void> showNotification(String title, String message, [int? id]) async {
    titles.add(title);
    messages.add(message);
  }
}

class _BlockingNotificationApi extends VoidNotificationApi {
  final Completer<void> _notificationCompleter = Completer<void>();
  int callCount = 0;

  @override
  Future<void> showNotification(String title, String message, [int? id]) {
    callCount++;
    return _notificationCompleter.future;
  }

  void completePendingNotification() {
    if (!_notificationCompleter.isCompleted) {
      _notificationCompleter.complete();
    }
  }
}
