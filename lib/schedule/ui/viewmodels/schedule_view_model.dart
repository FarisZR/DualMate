import 'dart:async';

import 'package:dualmate/common/ui/viewmodels/base_view_model.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/common/appstart/performance_fixture_mode.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';

class ScheduleViewModel extends BaseViewModel {
  final ScheduleSourceProvider _scheduleSourceProvider;
  Timer? _initialSetupTimer;
  bool _isDisposed = false;
  bool _initialized = false;

  bool _didSetupProperly = false;
  bool _isInitializingScheduleSource = true;
  bool _didAttemptSetup = false;

  bool get didSetupProperly => _didSetupProperly;
  bool get isInitializingScheduleSource => _isInitializingScheduleSource;
  bool get didAttemptSetup => _didAttemptSetup;

  /// A timetable is saved but its link or account cannot be used, as opposed
  /// to the student never having set one up (or having skipped it).
  bool get hasUnusableTimetable =>
      !_didSetupProperly && _scheduleSourceProvider.timetables.isNotEmpty;

  ScheduleViewModel(this._scheduleSourceProvider);

  void initialize() {
    if (_initialized) return;
    _initialized = true;
    if (!_isInitializingScheduleSource) {
      _isInitializingScheduleSource = true;
      notifyIfMounted("isInitializingScheduleSource");
    }
    _scheduleSourceProvider.addDidChangeScheduleSourceCallback(
      onDidChangeScheduleSource,
    );
    _didSetupProperly = _scheduleSourceProvider.didSetupCorrectly();
    _scheduleInitialSetup();
  }

  void _scheduleInitialSetup() {
    if (isPerformanceFixtureMode) {
      // The profile harness validates and installs its deterministic local
      // source during app initialization, before this view model registers
      // its source-change callback. Mark setup complete even when the last
      // timetable was subsequently removed.
      _isInitializingScheduleSource = false;
      _didAttemptSetup = true;
      notifyIfMounted("isInitializingScheduleSource");
      return;
    }
    _initialSetupTimer?.cancel();
    _initialSetupTimer = Timer(const Duration(seconds: 1), () {
      if (_isDisposed) return;
      _didAttemptSetup = true;
      _isInitializingScheduleSource = true;
      notifyIfMounted("isInitializingScheduleSource");
      _scheduleSourceProvider.setupScheduleSource().then((_) {
        if (_isDisposed) return;
        if (_isInitializingScheduleSource) {
          _isInitializingScheduleSource = false;
          notifyIfMounted("isInitializingScheduleSource");
        }
      });
    });
  }

  void onDidChangeScheduleSource(ScheduleSource scheduleSource, bool valid) {
    if (_isDisposed) return;
    _didAttemptSetup = true;
    _didSetupProperly = valid;
    if (_isInitializingScheduleSource) {
      _isInitializingScheduleSource = false;
      notifyIfMounted("isInitializingScheduleSource");
    }
    notifyIfMounted("didSetupProperly");
  }

  @override
  void dispose() {
    _isDisposed = true;
    _initialSetupTimer?.cancel();
    _scheduleSourceProvider.removeDidChangeScheduleSourceCallback(
      onDidChangeScheduleSource,
    );
    super.dispose();
  }
}
