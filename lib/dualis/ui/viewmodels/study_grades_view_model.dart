import 'dart:async';

import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/logging/app_diagnostics.dart';
import 'package:dualmate/common/logging/diagnostic_exception_filter.dart';
import 'package:dualmate/common/logging/performance_telemetry.dart';
import 'package:dualmate/common/ui/viewmodels/base_view_model.dart';
import 'package:dualmate/common/util/cancelable_mutex.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/dualis/model/credentials.dart';
import 'package:dualmate/dualis/model/module.dart';
import 'package:dualmate/dualis/model/semester.dart';
import 'package:dualmate/dualis/model/study_grades.dart';
import 'package:dualmate/dualis/service/dualis_service.dart';
import 'package:dualmate/schedule/model/schedule_source_type.dart';
import 'package:flutter/foundation.dart';

enum LoginState {
  Initializing,
  LoggedOut,
  LoggingIn,
  RestoringSession,
  LoggingOut,
  LoggedIn,
  LoginFailed,
}

class StudyGradesViewModel extends BaseViewModel {
  static const Duration _staleRefreshDuration = Duration(hours: 6);

  final DualisService _dualisService;

  final PreferencesProvider _preferencesProvider;
  final ScheduleSourceProvider _scheduleSourceProvider;

  LoginState _loginState = LoginState.Initializing;
  LoginState get loginState => _loginState;

  StudyGrades? _studyGrades;
  bool get hasStudyGrades => _studyGrades != null;
  StudyGrades get studyGrades => _studyGrades ?? StudyGrades(0, 0, 0, 0);

  List<Module> _allModules = [];
  List<Module> get allModules => _allModules;

  List<String> _semesterNames = [];
  List<String> get allSemesterNames => _semesterNames;

  Semester _currentSemester = Semester("", []);
  Semester get currentSemester => _currentSemester;

  String _currentSemesterName = "";
  String get currentSemesterName => _currentSemesterName;

  final _studyGradesLoad = _DualisLoad("studyGrades", "isLoadingStudyGrades");
  final _allModulesLoad = _DualisLoad("allModules", "isLoadingAllModules");
  final _semesterNamesLoad = _DualisLoad(
    "semesterNames",
    "isLoadingSemesterNames",
  );
  final _currentSemesterLoad = _DualisLoad(
    "currentSemester",
    "isLoadingCurrentSemester",
  );

  bool get isLoadingStudyGrades => _studyGradesLoad.isLoading;
  bool get isLoadingAllModules => _allModulesLoad.isLoading;
  bool get isLoadingSemesterNames => _semesterNamesLoad.isLoading;
  bool get isLoadingCurrentSemester => _currentSemesterLoad.isLoading;

  bool _pageActivationInFlight = false;
  Future<bool>? _runningRefresh;

  /// Whether the last request failed; what is on screen may be outdated.
  bool _refreshFailed = false;
  bool get refreshFailed => _refreshFailed;

  bool _autoRestoreSuppressed = false;

  StudyGradesViewModel(
    this._preferencesProvider,
    this._dualisService,
    this._scheduleSourceProvider,
  );

  Future<bool> login(Credentials credentials) async {
    _autoRestoreSuppressed = false;
    return _loginWithCredentials(
      credentials,
      inProgressState: LoginState.LoggingIn,
      failureState: LoginState.LoginFailed,
    );
  }

  Future<void> onPageVisible() async {
    if (_pageActivationInFlight || isDisposed) {
      return;
    }

    await PerformanceTelemetry.instance.measureTask(
      'dualis.open',
      args: {'sourceType': 'unknown'},
      action: (_) async {
        _pageActivationInFlight = true;
        try {
          if (_loginState == LoginState.LoggedIn) {
            if (await _isRefreshStale()) {
              await refreshData(force: true);
            }
            return;
          }

          if (_loginState == LoginState.LoggingIn ||
              _loginState == LoginState.LoggingOut ||
              _loginState == LoginState.RestoringSession) {
            return;
          }

          await restoreSessionIfPossible();
        } finally {
          _pageActivationInFlight = false;
        }
      },
    );
  }

  Future<bool> restoreSessionIfPossible() async {
    if (_autoRestoreSuppressed) {
      _loginState = LoginState.LoggedOut;
      notifyListeners("loginState");
      return false;
    }

    final credentials = await _preferencesProvider.loadDualisCredentials();
    if (credentials.username.isEmpty || credentials.password.isEmpty) {
      _loginState = LoginState.LoggedOut;
      notifyListeners("loginState");
      return false;
    }

    return _loginWithCredentials(
      credentials,
      inProgressState: LoginState.RestoringSession,
      failureState: LoginState.LoggedOut,
    );
  }

  Future<void> clearCredentials() async {
    await _preferencesProvider.setStoreDualisCredentials(false);

    // A Dualis timetable keeps using these credentials.
    final timetables = await _scheduleSourceProvider.loadTimetables();
    if (timetables.sources.any(
      (source) => source.type == ScheduleSourceType.Dualis,
    )) {
      return;
    }

    await _preferencesProvider.clearDualisCredentials();
  }

  Future<Credentials> loadCredentials() async {
    return await _preferencesProvider.loadDualisCredentials();
  }

  Future<void> saveCredentials(Credentials credentials) async {
    await _preferencesProvider.storeDualisCredentials(credentials);
    await _preferencesProvider.setStoreDualisCredentials(true);
  }

  Future<bool> getDoSaveCredentials() {
    return _preferencesProvider.getStoreDualisCredentials();
  }

  Future<bool> loadStudyGrades() async {
    final loaded = await _load(
      _studyGradesLoad,
      query: _dualisService.queryStudyGrades,
      count: (_) => 1,
      apply: (grades) => _studyGrades = grades,
      reportExpectedFailures: true,
    );
    return loaded ?? false;
  }

  Future<void> loadAllModules() async {
    await _load(
      _allModulesLoad,
      query: _dualisService.queryAllModules,
      count: (modules) => modules.length,
      apply: (modules) => _allModules = modules,
    );
  }

  Future<void> loadSemester(String semesterName, {bool force = false}) async {
    if (_currentSemesterName == semesterName &&
        (!force || _currentSemesterLoad.isLoading)) {
      return;
    }

    await _preferencesProvider.setLastViewedSemester(semesterName);

    // Refreshing the shown semester keeps its grades readable meanwhile.
    if (_currentSemesterName != semesterName) {
      _currentSemester = Semester("", []);
    }
    _currentSemesterName = semesterName;
    _currentSemesterLoad.isLoading = true;
    notifyListeners("currentSemesterName");
    notifyListeners("currentSemester");

    await _load(
      _currentSemesterLoad,
      query: (token) => _dualisService.querySemester(semesterName, token),
      count: (semester) => semester.modules.length,
      apply: (semester) => _currentSemester = semester,
    );
  }

  Future<void> loadSemesterNames({
    String? preferredSemesterName,
    bool forceCurrentSemesterReload = false,
  }) async {
    final loaded = await _load(
      _semesterNamesLoad,
      query: _dualisService.querySemesterNames,
      count: (names) => names.length,
      apply: (names) => _semesterNames = names,
    );

    if (loaded != null) {
      await _loadInitialSemester(
        preferredSemesterName: preferredSemesterName,
        force: forceCurrentSemesterReload,
      );
    }
  }

  /// Runs one load of [load], cancelling the previous one. Returns null when a
  /// newer load superseded it, otherwise whether the result was applied.
  Future<bool?> _load<T>(
    _DualisLoad load, {
    required Future<T> Function(CancellationToken token) query,
    required int Function(T result) count,
    required void Function(T result) apply,
    bool reportExpectedFailures = false,
  }) async {
    final epoch = ++load.epoch;
    load.isLoading = true;
    notifyListeners(load.loadingProperty);

    await load.mutex.acquireAndCancelOther();
    if (epoch != load.epoch) {
      load.mutex.release();
      return null;
    }

    var loaded = false;
    try {
      final result = await PerformanceTelemetry.instance.measureTask(
        'dualis.results.parse',
        args: {'sourceType': 'unknown'},
        action: (task) async {
          final result = await query(load.mutex.token);
          task.setData('loadedEntryCount', count(result));
          return result;
        },
      );
      _applyDualisState(() => apply(result));
      loaded = true;
    } on OperationCancelledException catch (_) {
    } catch (error, stackTrace) {
      if (!reportExpectedFailures ||
          !shouldSuppressDiagnosticsException(error)) {
        rethrow;
      }
      unawaited(
        AppDiagnostics.instance.reportCaughtException(
          error,
          stackTrace,
          message: 'Dualis study-grades refresh failed',
          tags: const {'feature': 'dualis', 'operation': 'study_grades'},
        ),
      );
    } finally {
      load.mutex.release();
      // A newer load owns the loading state, so this one ends silently.
      if (epoch != load.epoch) return null;
      load.isLoading = false;
      notifyListeners(load.valueProperty);
      notifyListeners(load.loadingProperty);
    }

    return loaded;
  }

  /// Loads a semester the student picked. Picking the shown one again only
  /// does something if its grades are missing, such as after a failed load.
  Future<void> selectSemester(String semesterName) async {
    if (semesterName == _currentSemesterName &&
        _currentSemester.modules.isNotEmpty) {
      return;
    }
    try {
      await loadSemester(semesterName, force: true);
      _setRefreshFailed(false);
    } catch (error, stackTrace) {
      _setRefreshFailed(true);
      if (!shouldSuppressDiagnosticsException(error)) {
        Error.throwWithStackTrace(error, stackTrace);
      }
    }
  }

  /// Returns whether everything could be loaded. A pull while a refresh is
  /// running waits for that one.
  Future<bool> refreshData({bool force = false}) {
    if (_loginState != LoginState.LoggedIn) return Future.value(false);
    final running = _runningRefresh;
    if (running != null) return running;

    late final Future<bool> refresh;
    refresh = _refreshData(force: force).whenComplete(() {
      if (identical(_runningRefresh, refresh)) _runningRefresh = null;
    });
    return _runningRefresh = refresh;
  }

  Future<bool> _refreshData({required bool force}) async {
    var succeeded = false;
    try {
      if (force) {
        _dualisService.clearCache();
      }

      final preferredSemesterName = _currentSemesterName;
      final studyGradesLoad = loadStudyGrades();
      await Future.wait<void>([
        studyGradesLoad.then<void>((_) {}),
        loadAllModules(),
        loadSemesterNames(
          preferredSemesterName: preferredSemesterName,
          forceCurrentSemesterReload: preferredSemesterName.isNotEmpty,
        ),
      ]);

      if (await studyGradesLoad) {
        await _preferencesProvider.setDualisLastRefreshAt(DateTime.now());
        succeeded = true;
      }
    } catch (error, stackTrace) {
      if (!shouldSuppressDiagnosticsException(error)) {
        Error.throwWithStackTrace(error, stackTrace);
      }
    } finally {
      // Logging out cancels the loads, which is not a failure to report.
      _setRefreshFailed(!succeeded && _loginState == LoginState.LoggedIn);
    }
    return succeeded;
  }

  void _setRefreshFailed(bool failed) {
    if (_refreshFailed == failed) return;
    _refreshFailed = failed;
    notifyIfMounted("refreshFailed");
  }

  Future<void> _loadInitialSemester({
    String? preferredSemesterName,
    bool force = false,
  }) async {
    if (_semesterNames.isEmpty) return;

    var requestedSemester = preferredSemesterName ?? _currentSemesterName;
    if (requestedSemester.isNotEmpty &&
        _semesterNames.contains(requestedSemester)) {
      await loadSemester(requestedSemester, force: force);
      return;
    }

    var lastViewedSemester = await _preferencesProvider.getLastViewedSemester();

    if (_semesterNames.contains(lastViewedSemester)) {
      await loadSemester(lastViewedSemester, force: force);
    } else {
      await loadSemester(_semesterNames.first, force: force);
    }
  }

  Future<void> logout() async {
    _autoRestoreSuppressed = true;
    _loginState = LoginState.LoggingOut;
    notifyListeners("loginState");

    for (final load in [
      _semesterNamesLoad,
      _currentSemesterLoad,
      _allModulesLoad,
      _studyGradesLoad,
    ]) {
      load.mutex.cancel();
    }

    await _dualisService.logout();

    _loginState = LoginState.LoggedOut;
    _runningRefresh = null;
    _refreshFailed = false;
    _studyGrades = null;
    _allModules = [];
    _semesterNames = [];
    _currentSemester = Semester("", []);
    _currentSemesterName = "";
    _studyGradesLoad.isLoading = false;
    _allModulesLoad.isLoading = false;
    _semesterNamesLoad.isLoading = false;
    _currentSemesterLoad.isLoading = false;

    notifyListeners();
  }

  Future<bool> _loginWithCredentials(
    Credentials credentials, {
    required LoginState inProgressState,
    required LoginState failureState,
  }) async {
    _loginState = inProgressState;
    notifyListeners("loginState");

    bool success;

    try {
      var result = await PerformanceTelemetry.instance.measureTask(
        'dualis.login.request',
        args: {'sourceType': 'unknown'},
        action: (task) async {
          final loginResult = await _dualisService.login(
            credentials.username,
            credentials.password,
          );
          task.setData(
            'result',
            loginResult == LoginResult.LoggedIn ? 'success' : 'network_error',
          );
          return loginResult;
        },
      );

      success = result == LoginResult.LoggedIn;
    } on OperationCancelledException catch (_) {
      success = false;
    } catch (_) {
      success = false;
    }

    _loginState = success ? LoginState.LoggedIn : failureState;

    notifyListeners("loginState");

    if (!success) {
      return false;
    }

    unawaited(refreshData(force: true));
    return true;
  }

  void _applyDualisState(VoidCallback action) {
    PerformanceTelemetry.instance.measureSync(
      'dualis.state.apply',
      args: {'sourceType': 'unknown'},
      action: (_) {
        action();
      },
    );
  }

  Future<bool> _isRefreshStale() async {
    final lastRefreshAt = await _preferencesProvider.getDualisLastRefreshAt();
    if (lastRefreshAt == null) {
      return true;
    }

    return DateTime.now().difference(lastRefreshAt) >= _staleRefreshDuration;
  }
}

class _DualisLoad {
  final String valueProperty;
  final String loadingProperty;
  final CancelableMutex mutex = CancelableMutex();
  int epoch = 0;
  bool isLoading = false;

  _DualisLoad(this.valueProperty, this.loadingProperty);
}
