import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:dualmate/schedule/ui/viewmodels/weekly_schedule_view_model.dart';
import 'package:dualmate/schedule/ui/weeklyschedule/weekly_schedule_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

WeeklyScheduleViewModel weeklyModel(
  ScheduleProvider provider, {
  bool useMemoryCache = true,
}) => (useMemoryCache ? WeeklyScheduleViewModel.new : _UncachedWeeklyModel.new)(
  provider,
  _TestSources(),
  nowProvider: () => DateTime(2026, 12, 1, 10),
);

class _UncachedWeeklyModel extends WeeklyScheduleViewModel {
  _UncachedWeeklyModel(
    super.scheduleProvider,
    super.scheduleSourceProvider, {
    super.nowProvider,
  });

  @override
  Schedule? getCachedWeek(DateTime start, DateTime end) => null;
}

Widget weeklyTestApp(
  WeeklyScheduleViewModel viewModel, {
  TextScaler? textScaler,
}) {
  return ChangeNotifierProvider<WeeklyScheduleViewModel>.value(
    value: viewModel,
    child: MaterialApp(
      localizationsDelegates: const [
        LocalizationDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('en'), Locale('de')],
      builder: textScaler == null
          ? null
          : (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: textScaler),
              child: child!,
            ),
      home: const Scaffold(body: WeeklySchedulePage()),
    ),
  );
}

class _TestSources implements ScheduleSourceProvider {
  final ScheduleSource _source = _FakeScheduleSource();

  @override
  ScheduleSource get currentScheduleSource => _source;

  @override
  bool didSetupCorrectly() => true;

  @override
  void addDidChangeScheduleSourceCallback(OnDidChangeScheduleSource callback) {}

  @override
  void removeDidChangeScheduleSourceCallback(
    OnDidChangeScheduleSource callback,
  ) {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected call: $invocation');
}

class _FakeScheduleSource implements ScheduleSource {
  @override
  bool canQuery() => true;

  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? cancellationToken,
  ]) async => ScheduleQueryResult(Schedule(), const []);
}

ScheduleEntry classEntry(DateTime day, String title) => ScheduleEntry(
  start: DateTime(day.year, day.month, day.day, 9),
  end: DateTime(day.year, day.month, day.day, 10),
  title: title,
  details: '',
  professor: '',
  room: '',
  type: ScheduleEntryType.Class,
);

class TestScheduleProvider implements ScheduleProvider {
  final List<ScheduleEntry> remote;
  bool online = false;
  bool incomplete = false;
  String? url;
  final requestedWeeks = <DateTime>[];
  int get fetches => requestedWeeks.length;
  int _inFlight = 0;
  int maxConcurrentFetches = 0;
  final _stored = <DateTime, Schedule>{};
  Duration cacheDelay = Duration.zero;
  Duration remoteDelay = const Duration(milliseconds: 20);

  TestScheduleProvider(this.remote);

  void seedCache(DateTime weekStart, List<ScheduleEntry> entries) {
    _stored[weekStart] = Schedule.fromList(entries);
  }

  @override
  Future<Schedule> getCachedSchedule(DateTime start, DateTime end) async {
    if (cacheDelay > Duration.zero) await Future<void>.delayed(cacheDelay);
    return _stored[start] ?? Schedule();
  }

  @override
  Future<DateTime?> getLastQueryTimeForWindow(
    DateTime start,
    DateTime end,
  ) async => _stored.containsKey(start) ? DateTime(2026, 12, 1, 10) : null;

  @override
  Future<ScheduleQueryResult> getUpdatedSchedule(
    DateTime start,
    DateTime end,
    CancellationToken cancellationToken, {
    ScheduleRefreshOrigin origin = ScheduleRefreshOrigin.userBrowsing,
  }) async {
    requestedWeeks.add(start);
    _inFlight++;
    if (_inFlight > maxConcurrentFetches) maxConcurrentFetches = _inFlight;
    try {
      if (remoteDelay > Duration.zero) await Future<void>.delayed(remoteDelay);
      if (!online) {
        throw ScheduleQueryFailedException(StateError('offline'));
      }
      final schedule = Schedule.fromList([
        for (final entry in remote)
          if (entry.start.isBefore(end) && entry.end.isAfter(start)) entry,
      ]);
      if (url case final page?) schedule.urls.add(page);
      if (incomplete) {
        return ScheduleQueryResult(
          schedule,
          const [],
          incompleteSources: {'extra'},
          browserFallbackUrl: url,
        );
      }
      _stored[start] = schedule;
      return ScheduleQueryResult(schedule, const []);
    } finally {
      _inFlight--;
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected ScheduleProvider call: $invocation');
}
