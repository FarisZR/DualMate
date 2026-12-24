import 'package:dualmate/common/util/service_request_failed.dart';

import 'dart:async';

import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/dualis/model/credentials.dart';
import 'package:dualmate/dualis/model/module.dart';
import 'package:dualmate/dualis/model/semester.dart';
import 'package:dualmate/dualis/model/study_grades.dart';
import 'package:dualmate/dualis/service/dualis_service.dart';
import 'package:dualmate/dualis/ui/viewmodels/study_grades_view_model.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:dualmate/schedule/model/timetable_configuration.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../schedule/schedule_test_data.dart';
import '../../../support/in_memory_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'login falls back to LoginFailed on unexpected service errors',
    () async {
      final service = _StudyGradesTestService(
        loginThrows: true,
        blockFirstModulesRequest: false,
      );
      final viewModel = StudyGradesViewModel(
        _buildPreferences(),
        service,
        _noTimetables(),
      );
      addTearDown(viewModel.dispose);

      final success = await viewModel.login(Credentials('u', 'p'));

      expect(success, isFalse);
      expect(viewModel.loginState, LoginState.LoginFailed);
    },
  );

  test(
    'loadAllModules keeps loading=true for the newest in-flight request',
    () async {
      final service = _StudyGradesTestService();
      final viewModel = StudyGradesViewModel(
        _buildPreferences(),
        service,
        _noTimetables(),
      );
      addTearDown(viewModel.dispose);

      unawaited(viewModel.loadAllModules());
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(viewModel.isLoadingAllModules, isTrue);

      unawaited(viewModel.loadAllModules());
      await service.secondModulesRequestStarted.future;
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(viewModel.isLoadingAllModules, isTrue);

      service.releaseSecondModulesRequest();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(viewModel.isLoadingAllModules, isFalse);
    },
  );

  test(
    'loadAllModules notifies loading cleanup after an unexpected failure',
    () async {
      final service = _StudyGradesTestService(blockFirstModulesRequest: false)
        ..queryAllModulesError = StateError('module parser regression');
      final viewModel = StudyGradesViewModel(
        _buildPreferences(),
        service,
        _noTimetables(),
      );
      addTearDown(viewModel.dispose);
      final loadingStates = <bool>[];
      var contentNotifications = 0;
      viewModel.addListener(
        (_) => loadingStates.add(viewModel.isLoadingAllModules),
        const ['isLoadingAllModules'],
      );
      viewModel.addListener((_) => contentNotifications += 1, const [
        'allModules',
      ]);

      await expectLater(viewModel.loadAllModules(), throwsA(isA<StateError>()));

      expect(loadingStates, <bool>[true, false]);
      expect(contentNotifications, 1);
    },
  );

  test(
    'loadSemester notifies loading cleanup after an unexpected failure',
    () async {
      final service = _StudyGradesTestService(blockFirstModulesRequest: false)
        ..querySemesterError = StateError('semester parser regression');
      final viewModel = StudyGradesViewModel(
        _buildPreferences(),
        service,
        _noTimetables(),
      );
      addTearDown(viewModel.dispose);
      final loadingStates = <bool>[];
      var contentNotifications = 0;
      viewModel.addListener(
        (_) => loadingStates.add(viewModel.isLoadingCurrentSemester),
        const ['isLoadingCurrentSemester'],
      );
      viewModel.addListener((_) => contentNotifications += 1, const [
        'currentSemester',
      ]);

      await expectLater(
        viewModel.loadSemester('SoSe2026'),
        throwsA(isA<StateError>()),
      );

      expect(loadingStates, <bool>[true, false]);
      expect(contentNotifications, 2);
    },
  );

  test(
    'loadSemesterNames notifies loading cleanup after an unexpected failure',
    () async {
      final service = _StudyGradesTestService(blockFirstModulesRequest: false)
        ..querySemesterNamesError = StateError('semester names regression');
      final viewModel = StudyGradesViewModel(
        _buildPreferences(),
        service,
        _noTimetables(),
      );
      addTearDown(viewModel.dispose);
      final loadingStates = <bool>[];
      var contentNotifications = 0;
      viewModel.addListener(
        (_) => loadingStates.add(viewModel.isLoadingSemesterNames),
        const ['isLoadingSemesterNames'],
      );
      viewModel.addListener((_) => contentNotifications += 1, const [
        'semesterNames',
      ]);

      await expectLater(
        viewModel.loadSemesterNames(),
        throwsA(isA<StateError>()),
      );

      expect(loadingStates, <bool>[true, false]);
      expect(contentNotifications, 1);
    },
  );

  test('loadAllModules ignores stale cleanup notifications', () async {
    final service = _OverlappingLoadsService();
    final viewModel = StudyGradesViewModel(
      _buildPreferences(),
      service,
      _noTimetables(),
    );
    addTearDown(viewModel.dispose);

    await _expectStaleCleanupNotificationsIgnored(
      viewModel: viewModel,
      requests: service.allModulesRequests,
      startOlderLoad: viewModel.loadAllModules,
      startNewerLoad: viewModel.loadAllModules,
      completeRequest: (index) =>
          service.allModulesRequests.complete(index, const <Module>[]),
      contentProperty: 'allModules',
      loadingProperty: 'isLoadingAllModules',
      isLoading: () => viewModel.isLoadingAllModules,
    );
  });

  test('loadSemester ignores stale cleanup notifications', () async {
    final service = _OverlappingLoadsService();
    final viewModel = StudyGradesViewModel(
      _buildPreferences(),
      service,
      _noTimetables(),
    );
    addTearDown(viewModel.dispose);

    await _expectStaleCleanupNotificationsIgnored(
      viewModel: viewModel,
      requests: service.semesterRequests,
      startOlderLoad: () => viewModel.loadSemester('Older'),
      startNewerLoad: () => viewModel.loadSemester('Newer'),
      completeRequest: (index) => service.semesterRequests.complete(
        index,
        Semester(index == 0 ? 'Older' : 'Newer', const <Module>[]),
      ),
      contentProperty: 'currentSemester',
      loadingProperty: 'isLoadingCurrentSemester',
      isLoading: () => viewModel.isLoadingCurrentSemester,
    );
  });

  test('loadSemesterNames ignores stale cleanup notifications', () async {
    final service = _OverlappingLoadsService();
    final viewModel = StudyGradesViewModel(
      _buildPreferences(),
      service,
      _noTimetables(),
    );
    addTearDown(viewModel.dispose);

    await _expectStaleCleanupNotificationsIgnored(
      viewModel: viewModel,
      requests: service.semesterNamesRequests,
      startOlderLoad: viewModel.loadSemesterNames,
      startNewerLoad: viewModel.loadSemesterNames,
      completeRequest: (index) =>
          service.semesterNamesRequests.complete(index, const <String>[]),
      contentProperty: 'semesterNames',
      loadingProperty: 'isLoadingSemesterNames',
      isLoading: () => viewModel.isLoadingSemesterNames,
    );
  });

  for (final usesDualisTimetable in [true, false]) {
    test('logging out of grades keeps credentials only for a Dualis timetable, '
        'timetable=$usesDualisTimetable', () async {
      final preferences = _buildPreferences();
      await preferences.storeDualisCredentials(Credentials('user', 'pass'));
      final viewModel = StudyGradesViewModel(
        preferences,
        _StudyGradesTestService(blockFirstModulesRequest: false),
        _noTimetables([
          if (usesDualisTimetable)
            TimetableConfiguration(
              id: 'dualis:user',
              label: 'Dualis',
              type: ScheduleSourceType.Dualis,
              value: 'user',
            ),
        ]),
      );
      addTearDown(viewModel.dispose);

      await viewModel.clearCredentials();

      expect(
        (await preferences.loadDualisCredentials()).username,
        usesDualisTimetable ? 'user' : isEmpty,
      );
    });
  }

  test(
    'restores the Dualis session from saved credentials on page open',
    () async {
      final preferences = _buildPreferences();
      await preferences.storeDualisCredentials(
        Credentials('saved-user', 'saved-pass'),
      );
      final service = _StudyGradesTestService(blockFirstModulesRequest: false);
      final viewModel = StudyGradesViewModel(
        preferences,
        service,
        _noTimetables(),
      );
      addTearDown(viewModel.dispose);

      final success = await viewModel.restoreSessionIfPossible();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(success, isTrue);
      expect(service.loginCalls, 1);
      expect(service.lastLoginUsername, 'saved-user');
      expect(service.lastLoginPassword, 'saved-pass');
      expect(viewModel.loginState, LoginState.LoggedIn);
      expect(service.clearCacheCalls, 1);
    },
  );

  test(
    'refreshData(force: true) clears cached Dualis data before reloading',
    () async {
      final preferences = _buildPreferences();
      final service = _StudyGradesTestService(blockFirstModulesRequest: false);
      final viewModel = StudyGradesViewModel(
        preferences,
        service,
        _noTimetables(),
      );
      addTearDown(viewModel.dispose);

      final success = await viewModel.login(Credentials('u', 'p'));
      expect(success, isTrue);

      await _waitForDualisRefresh(preferences);

      service.resetCallCounters();

      await viewModel.refreshData(force: true);

      expect(service.clearCacheCalls, 1);
      expect(service.queryStudyGradesCalls, 1);
      expect(service.queryAllModulesCalls, 1);
      expect(service.querySemesterNamesCalls, 1);
    },
  );

  test('refreshData absorbs expected external failures', () async {
    final preferences = _buildPreferences();
    final service = _StudyGradesTestService(blockFirstModulesRequest: false);
    final viewModel = StudyGradesViewModel(
      preferences,
      service,
      _noTimetables(),
    );
    addTearDown(viewModel.dispose);

    expect(await viewModel.login(Credentials('u', 'p')), isTrue);
    await _waitForDualisRefresh(preferences);
    final lastSuccessfulRefresh = await preferences.getDualisLastRefreshAt();

    service.querySemesterNamesError = ServiceRequestFailed(
      'Http request failed!',
    );

    expect(viewModel.refreshFailed, isFalse);
    expect(await viewModel.refreshData(force: true), isFalse);
    expect(viewModel.refreshFailed, isTrue);
    expect(await preferences.getDualisLastRefreshAt(), lastSuccessfulRefresh);
    expect(viewModel.isLoadingSemesterNames, isFalse);

    service.querySemesterNamesError = null;
    expect(await viewModel.refreshData(force: true), isTrue);
    expect(viewModel.refreshFailed, isFalse);
  });

  test('picking a semester that failed to load tries again', () async {
    final service = _StudyGradesTestService(blockFirstModulesRequest: false);
    final viewModel = StudyGradesViewModel(
      _buildPreferences(),
      service,
      _noTimetables(),
    );
    addTearDown(viewModel.dispose);
    service.querySemesterError = ServiceRequestFailed('offline');
    await viewModel.selectSemester('WiSe 2025');
    expect(viewModel.refreshFailed, isTrue);

    await viewModel.selectSemester('WiSe 2025');
    expect(service.querySemesterCalls, 2);
    expect(viewModel.refreshFailed, isTrue);

    service.querySemesterError = null;
    await viewModel.selectSemester('WiSe 2025');
    expect(service.querySemesterCalls, 3);
    expect(viewModel.refreshFailed, isFalse);
  });

  test('refreshData still propagates unexpected failures', () async {
    final preferences = _buildPreferences();
    final service = _StudyGradesTestService(blockFirstModulesRequest: false);
    final viewModel = StudyGradesViewModel(
      preferences,
      service,
      _noTimetables(),
    );
    addTearDown(viewModel.dispose);

    expect(await viewModel.login(Credentials('u', 'p')), isTrue);
    await _waitForDualisRefresh(preferences);

    service.querySemesterNamesError = StateError('parser regression');

    await expectLater(
      viewModel.refreshData(force: true),
      throwsA(isA<StateError>()),
    );
    expect(viewModel.isLoadingSemesterNames, isFalse);
  });

  test('refreshData propagates unexpected study-grade failures', () async {
    final preferences = _buildPreferences();
    final service = _StudyGradesTestService(blockFirstModulesRequest: false);
    service.studyGradesResult = StudyGrades(1.7, 1.8, 210, 96);
    final viewModel = StudyGradesViewModel(
      preferences,
      service,
      _noTimetables(),
    );
    addTearDown(viewModel.dispose);

    expect(await viewModel.login(Credentials('u', 'p')), isTrue);
    await _waitForDualisRefresh(preferences);
    final lastSuccessfulRefreshAt = await preferences.getDualisLastRefreshAt();

    service.studyGradesError = StateError('student results unavailable');
    service.resetCallCounters();

    await expectLater(
      viewModel.refreshData(force: true),
      throwsA(isA<StateError>()),
    );

    expect(viewModel.isLoadingStudyGrades, isFalse);
    expect(service.queryStudyGradesCalls, 1);
    expect(viewModel.studyGrades.gpaTotal, 1.7);
    expect(viewModel.studyGrades.gpaMainModules, 1.8);
    expect(viewModel.studyGrades.creditsTotal, 210);
    expect(viewModel.studyGrades.creditsGained, 96);
    expect(await preferences.getDualisLastRefreshAt(), lastSuccessfulRefreshAt);
  });

  test('refreshData absorbs expected study-grade failures', () async {
    final preferences = _buildPreferences();
    final service = _StudyGradesTestService(blockFirstModulesRequest: false);
    service.studyGradesResult = StudyGrades(1.7, 1.8, 210, 96);
    final viewModel = StudyGradesViewModel(
      preferences,
      service,
      _noTimetables(),
    );
    addTearDown(viewModel.dispose);

    expect(await viewModel.login(Credentials('u', 'p')), isTrue);
    await _waitForDualisRefresh(preferences);
    final lastSuccessfulRefreshAt = await preferences.getDualisLastRefreshAt();

    service.studyGradesError = ServiceRequestFailed('Http request failed!');
    service.resetCallCounters();

    await expectLater(viewModel.refreshData(force: true), completes);

    expect(viewModel.isLoadingStudyGrades, isFalse);
    expect(service.queryStudyGradesCalls, 1);
    expect(viewModel.studyGrades.gpaTotal, 1.7);
    expect(viewModel.studyGrades.gpaMainModules, 1.8);
    expect(viewModel.studyGrades.creditsTotal, 210);
    expect(viewModel.studyGrades.creditsGained, 96);
    expect(await preferences.getDualisLastRefreshAt(), lastSuccessfulRefreshAt);
  });

  test('login refresh keeps the three Dualis branches concurrent', () async {
    final preferences = _buildPreferences();
    final service = _ParallelRefreshService();
    final viewModel = StudyGradesViewModel(
      preferences,
      service,
      _noTimetables(),
    );
    addTearDown(viewModel.dispose);

    expect(await viewModel.login(Credentials('u', 'p')), isTrue);

    await Future.wait<void>([
      service.studyGradesStarted.future,
      service.allModulesStarted.future,
      service.semesterNamesStarted.future,
    ]).timeout(const Duration(seconds: 2));

    expect(service.maximumConcurrentQueries, 3);

    service.releaseQueries();
    await _waitForDualisRefresh(preferences);
  });
}

Future<void> _waitForDualisRefresh(PreferencesProvider preferences) async {
  await Future.doWhile(() async {
    if (await preferences.getDualisLastRefreshAt() != null) {
      return false;
    }
    await Future<void>.delayed(const Duration(milliseconds: 1));
    return true;
  }).timeout(const Duration(seconds: 2));
}

Future<void> _waitUntil(bool Function() condition) async {
  await Future.doWhile(() async {
    if (condition()) {
      return false;
    }
    await Future<void>.delayed(const Duration(milliseconds: 1));
    return true;
  }).timeout(const Duration(seconds: 2));
}

Future<void> _expectStaleCleanupNotificationsIgnored<T>({
  required StudyGradesViewModel viewModel,
  required _ControllableRequests<T> requests,
  required Future<void> Function() startOlderLoad,
  required Future<void> Function() startNewerLoad,
  required void Function(int index) completeRequest,
  required String contentProperty,
  required String loadingProperty,
  required bool Function() isLoading,
}) async {
  var contentNotifications = 0;
  var loadingNotifications = 0;
  viewModel.addListener((_) => contentNotifications += 1, <String>[
    contentProperty,
  ]);
  viewModel.addListener((_) => loadingNotifications += 1, <String>[
    loadingProperty,
  ]);

  final olderLoad = startOlderLoad();
  await requests.waitForCount(1);
  final newerLoad = startNewerLoad();
  await _waitUntil(() => loadingNotifications >= 2);
  final contentCountAfterNewerStarted = contentNotifications;
  final loadingCountAfterNewerStarted = loadingNotifications;

  completeRequest(0);
  await olderLoad;
  await requests.waitForCount(2);

  expect(contentNotifications, contentCountAfterNewerStarted);
  expect(loadingNotifications, loadingCountAfterNewerStarted);
  expect(isLoading(), isTrue);

  completeRequest(1);
  await newerLoad;

  expect(contentNotifications, contentCountAfterNewerStarted + 1);
  expect(loadingNotifications, loadingCountAfterNewerStarted + 1);
  expect(isLoading(), isFalse);
}

ScheduleSourceProvider _noTimetables([
  List<TimetableConfiguration> timetables = const [],
]) {
  final sources = ScheduleSourceProvider(
    _buildPreferences(),
    true,
    TestTimetables(timetables),
  );
  sources.timetables = timetables;
  return sources;
}

PreferencesProvider _buildPreferences() {
  return PreferencesProvider(
    InMemoryPreferencesAccess(),
    InMemorySecureStorageAccess(),
  );
}

class _StudyGradesTestService extends DualisService {
  final bool loginThrows;
  final bool blockFirstModulesRequest;
  int _allModulesCallCount = 0;
  int loginCalls = 0;
  int clearCacheCalls = 0;
  int queryStudyGradesCalls = 0;
  int queryAllModulesCalls = 0;
  int querySemesterNamesCalls = 0;
  int querySemesterCalls = 0;
  Object? queryAllModulesError;
  Object? querySemesterNamesError;
  Object? querySemesterError;
  Object? studyGradesError;
  StudyGrades studyGradesResult = StudyGrades(0, 0, 0, 0);
  String? lastLoginUsername;
  String? lastLoginPassword;
  final Completer<void> secondModulesRequestStarted = Completer<void>();
  final Completer<void> _releaseSecondModulesRequest = Completer<void>();

  _StudyGradesTestService({
    this.loginThrows = false,
    this.blockFirstModulesRequest = true,
  });

  @override
  Future<LoginResult> login(
    String username,
    String password, [
    CancellationToken? cancellationToken,
  ]) async {
    loginCalls += 1;
    lastLoginUsername = username;
    lastLoginPassword = password;
    if (loginThrows) {
      throw Exception('login exploded');
    }
    return LoginResult.LoggedIn;
  }

  @override
  Future<List<Module>> queryAllModules([
    CancellationToken? cancellationToken,
  ]) async {
    queryAllModulesCalls += 1;
    _allModulesCallCount += 1;
    final token = cancellationToken;

    final error = queryAllModulesError;
    if (error != null) {
      throw error;
    }

    if (blockFirstModulesRequest) {
      if (_allModulesCallCount == 1) {
        while (token != null && !token.isCancelled()) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
        throw OperationCancelledException();
      }

      if (!secondModulesRequestStarted.isCompleted) {
        secondModulesRequestStarted.complete();
      }
      await _releaseSecondModulesRequest.future;
    }

    return const <Module>[];
  }

  void releaseSecondModulesRequest() {
    if (_releaseSecondModulesRequest.isCompleted) {
      return;
    }
    _releaseSecondModulesRequest.complete();
  }

  @override
  Future<StudyGrades> queryStudyGrades([
    CancellationToken? cancellationToken,
  ]) async {
    queryStudyGradesCalls += 1;
    final error = studyGradesError;
    if (error != null) {
      throw error;
    }
    return studyGradesResult;
  }

  @override
  Future<List<String>> querySemesterNames([
    CancellationToken? cancellationToken,
  ]) async {
    querySemesterNamesCalls += 1;
    final error = querySemesterNamesError;
    if (error != null) {
      throw error;
    }
    return const <String>['SoSe2026'];
  }

  @override
  Future<Semester> querySemester(
    String name, [
    CancellationToken? cancellationToken,
  ]) async {
    querySemesterCalls += 1;
    final error = querySemesterError;
    if (error != null) {
      throw error;
    }
    return Semester(name, const <Module>[]);
  }

  @override
  Future<void> logout([CancellationToken? cancellationToken]) async {}

  @override
  void clearCache() {
    clearCacheCalls += 1;
  }

  void resetCallCounters() {
    clearCacheCalls = 0;
    queryStudyGradesCalls = 0;
    queryAllModulesCalls = 0;
    querySemesterNamesCalls = 0;
    querySemesterCalls = 0;
  }
}

class _OverlappingLoadsService extends DualisService {
  final allModulesRequests = _ControllableRequests<List<Module>>();
  final semesterRequests = _ControllableRequests<Semester>();
  final semesterNamesRequests = _ControllableRequests<List<String>>();

  @override
  Future<LoginResult> login(
    String username,
    String password, [
    CancellationToken? cancellationToken,
  ]) async => LoginResult.LoggedIn;

  @override
  Future<List<Module>> queryAllModules([CancellationToken? cancellationToken]) {
    return allModulesRequests.add();
  }

  @override
  Future<Semester> querySemester(
    String name, [
    CancellationToken? cancellationToken,
  ]) {
    return semesterRequests.add();
  }

  @override
  Future<List<String>> querySemesterNames([
    CancellationToken? cancellationToken,
  ]) {
    return semesterNamesRequests.add();
  }

  @override
  Future<StudyGrades> queryStudyGrades([
    CancellationToken? cancellationToken,
  ]) async => StudyGrades(0, 0, 0, 0);

  @override
  Future<void> logout([CancellationToken? cancellationToken]) async {}

  @override
  void clearCache() {}
}

class _ControllableRequests<T> {
  final List<Completer<T>> _requests = [];

  Future<T> add() {
    final request = Completer<T>();
    _requests.add(request);
    return request.future;
  }

  Future<void> waitForCount(int count) {
    return _waitUntil(() => _requests.length >= count);
  }

  void complete(int index, T value) {
    _requests[index].complete(value);
  }
}

class _ParallelRefreshService extends DualisService {
  final Completer<void> studyGradesStarted = Completer<void>();
  final Completer<void> allModulesStarted = Completer<void>();
  final Completer<void> semesterNamesStarted = Completer<void>();
  final Completer<void> _release = Completer<void>();

  int _activeQueries = 0;
  int maximumConcurrentQueries = 0;

  @override
  Future<LoginResult> login(
    String username,
    String password, [
    CancellationToken? cancellationToken,
  ]) async => LoginResult.LoggedIn;

  @override
  Future<StudyGrades> queryStudyGrades([
    CancellationToken? cancellationToken,
  ]) async {
    studyGradesStarted.complete();
    await _waitForRelease();
    return StudyGrades(0, 0, 0, 0);
  }

  @override
  Future<List<Module>> queryAllModules([
    CancellationToken? cancellationToken,
  ]) async {
    allModulesStarted.complete();
    await _waitForRelease();
    return const <Module>[];
  }

  @override
  Future<List<String>> querySemesterNames([
    CancellationToken? cancellationToken,
  ]) async {
    semesterNamesStarted.complete();
    await _waitForRelease();
    return const <String>[];
  }

  Future<void> _waitForRelease() async {
    _activeQueries += 1;
    if (_activeQueries > maximumConcurrentQueries) {
      maximumConcurrentQueries = _activeQueries;
    }
    try {
      await _release.future;
    } finally {
      _activeQueries -= 1;
    }
  }

  void releaseQueries() {
    if (!_release.isCompleted) {
      _release.complete();
    }
  }

  @override
  Future<Semester> querySemester(
    String name, [
    CancellationToken? cancellationToken,
  ]) async => Semester(name, const <Module>[]);

  @override
  Future<void> logout([CancellationToken? cancellationToken]) async {}

  @override
  void clearCache() {}
}
