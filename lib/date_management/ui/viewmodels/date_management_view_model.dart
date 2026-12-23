import 'package:dualmate/common/util/service_request_failed.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:dualmate/common/appstart/performance_fixture_mode.dart';
import 'package:dualmate/common/logging/app_diagnostics.dart';
import 'package:dualmate/common/ui/viewmodels/base_view_model.dart';
import 'package:dualmate/common/util/cancelable_mutex.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/date_management/business/date_entry_provider.dart';
import 'package:dualmate/date_management/business/important_event_organizer.dart';
import 'package:dualmate/date_management/business/rapla_important_events_provider.dart';
import 'package:dualmate/date_management/model/date_range.dart';
import 'package:dualmate/date_management/model/date_database.dart';
import 'package:dualmate/date_management/model/date_entry.dart';
import 'package:dualmate/date_management/model/date_search_parameters.dart';
import 'package:dualmate/date_management/model/important_event.dart';
import 'package:dualmate/date_management/model/important_event_section.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/business/schedule_source_provider.dart';

const Duration _raplaWindowFreshness = Duration(minutes: 30);

@visibleForTesting
bool isRaplaWindowFetchStale(DateTime? fetchedAt, DateTime now) =>
    fetchedAt == null ||
    now.difference(fetchedAt).abs() > _raplaWindowFreshness;

Object _importantEventKey(ImportantEvent event) => (
  event.title,
  event.type,
  event.start,
  event.end,
  event.type == ScheduleEntryType.Exam ? event.professor : null,
);

class DateManagementViewModel extends BaseViewModel {
  final ScheduleSourceProvider timetableSourceProvider;
  final DateEntryProvider _dateEntryProvider;
  final PreferencesProvider _preferencesProvider;
  final RaplaImportantEventsProvider _raplaImportantEventsProvider;
  final ImportantEventOrganizer _importantEventOrganizer =
      ImportantEventOrganizer();

  final List<DateDatabase> _allDateDatabases = [
    DateDatabase("BWL-Bank", "Termine_BWL_Bank"),
    DateDatabase("Immobilienwirtschaft", "Termine_BWL_Immo"),
    DateDatabase(
      "Dienstleistungsmanagement Consulting & Sales",
      "Termine_DLM_Consult",
    ),
    DateDatabase("Dienstleistungsmanagement Logistik", "Termine_DLM_Logistik"),
    DateDatabase("Campus Horb Informatik", "Termine_Horb_INF"),
    DateDatabase("Campus Horb Maschinenbau", "Termine_Horb_MB"),
    DateDatabase("International Business", "Termine_IB"),
    DateDatabase("Informatik", "Termine_Informatik"),
    DateDatabase("MUK (DLM - C&S, LogM, MUK)", "Termine_MUK"),
    DateDatabase(
      "SO_GuO (Abweichungen und Ergänzungen zum Vorlesungsplan)",
      "Termine_SO_GuO",
    ),
    DateDatabase("Wirtschaftsingenieurwesen", "Termine_WIW"),
  ];
  List<DateDatabase> get allDateDatabases => _allDateDatabases;

  final CancelableMutex _updateMutex = CancelableMutex();
  bool _isDisposed = false;

  /// Work outside [_updateMutex]: paging and refreshing later windows. A new
  /// update supersedes it, so results of a replaced source never come back.
  CancellationToken _pageToken = CancellationToken();
  CancellationToken _laterWindowsToken = CancellationToken();

  void _cancelBackgroundWork() {
    _pageToken.cancel();
    _laterWindowsToken.cancel();
  }

  final List<String> _years = [];
  List<String> get years => _years;

  late String _currentSelectedYear;
  String get currentSelectedYear => _currentSelectedYear;

  List<DateEntry> _allDates = <DateEntry>[];
  List<DateEntry> get allDates => _allDates;

  List<DateEntry> get exportEntries {
    if (_useDhMineForDates) {
      return _allDates;
    }

    return _visibleImportantEvents
        .map(
          (event) => DateEntry(
            description: event.title,
            year: event.start.year.toString(),
            comment: '',
            databaseName: 'Rapla',
            start: event.start,
            end: event.end,
            room: '',
          ),
        )
        .toList(growable: false);
  }

  List<ImportantEvent> get _visibleImportantEvents {
    final events = <ImportantEvent>[];
    final seenKeys = <Object>{};
    void add(ImportantEvent event) {
      if (seenKeys.add(_importantEventKey(event))) events.add(event);
    }

    for (final section in _importantEventSections) {
      final header = section.header;
      if (header != null) add(header);
      section.events.forEach(add);
    }
    return events;
  }

  List<ImportantEvent> _importantEvents = <ImportantEvent>[];
  List<ImportantEvent> get importantEvents => _importantEvents;

  List<ImportantEventSection> _importantEventSections =
      <ImportantEventSection>[];
  List<ImportantEventSection> get importantEventSections =>
      _importantEventSections;

  bool _showPassedDates = false;
  bool get showPassedDates => _showPassedDates;

  bool _showFutureDates = true;
  bool get showFutureDates => _showFutureDates;

  bool _hasLoadedDates = false;
  bool get hasLoadedDates => _hasLoadedDates;
  bool _isLoading = false;
  bool get isLoading => _isLoading;

  Future<void>? _preparationFuture;
  Future<void>? _pageInitializationFuture;
  int? _timetableRevision;
  Set<String> _timetableIdentities = {};

  late final StreamSubscription<bool> _dateSourceSubscription;

  bool _useDhMineForDates = false;
  bool get useDhMineForDates => _useDhMineForDates;

  bool _raplaUrlValid = true;
  bool get raplaUrlValid => _raplaUrlValid;
  bool get bothSourcesUnconfigured => !_useDhMineForDates && !_raplaUrlValid;

  final Map<DateRange, DateTime> _raplaWindowFetchedAt = {};
  DateRange? _nextRaplaWindow;
  DateTime? _cachedRaplaWindowEnd;
  bool _hasMoreRaplaPages = true;
  bool get hasMoreRaplaPages => _hasMoreRaplaPages;
  DateTime? _lastRaplaPageRequestAt;
  final Duration _raplaPageCooldown = const Duration(seconds: 30);
  DateTime? _lastNonHolidayEventEnd;
  bool _isLoadingNextRaplaPage = false;
  bool get isLoadingNextRaplaPage => _isLoadingNextRaplaPage;
  bool _nextRaplaPageFailed = false;
  bool get nextRaplaPageFailed => _nextRaplaPageFailed;

  late DateDatabase _currentDateDatabase;
  DateDatabase get currentDateDatabase => _currentDateDatabase;

  int _dateEntriesKeyIndex = 0;
  int get dateEntriesKeyIndex => _dateEntriesKeyIndex;

  bool _updateFailed = false;
  bool get updateFailed => _updateFailed;

  DateSearchParameters get dateSearchParameters => DateSearchParameters(
    showPassedDates,
    showFutureDates,
    currentSelectedYear,
    currentDateDatabase.id,
  );

  DateManagementViewModel(
    this._dateEntryProvider,
    this._preferencesProvider,
    this._raplaImportantEventsProvider,
    this.timetableSourceProvider,
  ) {
    _dateSourceSubscription = _preferencesProvider.dateSourceChanges.listen(
      _changeDateSource,
    );
    _buildYearsArray();
    _currentSelectedYear = DateTime.now().year.toString();
    _currentDateDatabase = _allDateDatabases.first;
    timetableSourceProvider.addDidChangeScheduleSourceCallback(
      _timetableChanged,
    );
  }

  void _timetableChanged(ScheduleSource _, bool __) {
    if (_isDisposed) return;
    final provider = timetableSourceProvider;
    final identities = provider.activeSourceIdentities.toSet();
    final previousRevision = _timetableRevision;
    final unchanged =
        previousRevision == provider.configurationRevision &&
        setEquals(_timetableIdentities, identities);
    _timetableRevision = provider.configurationRevision;
    _timetableIdentities = identities;
    // Initial source setup can happen inside this page's own refresh.
    if (previousRevision == null || unchanged) return;
    _pageInitializationFuture = null;
    if (!_useDhMineForDates) {
      _updateMutex.cancel();
      _cancelBackgroundWork();
      _setImportantEvents([]);
      unawaited(updateDates());
    }
  }

  Future<bool> _hasTimetable() async {
    final snapshot = await timetableSourceProvider.loadTimetables();
    if (_timetableRevision == null) {
      _timetableRevision = snapshot.revision;
      _timetableIdentities = snapshot.sources
          .map((source) => source.id)
          .toSet();
    }
    return snapshot.sources.isNotEmpty;
  }

  void initialize() {
    unawaited(_initializeForPage());
  }

  Future<void> prepare() {
    final existingPreparation = _preparationFuture;
    if (existingPreparation != null) {
      return existingPreparation;
    }

    final preparation = _loadDefaultSelection().catchError((error, trace) {
      print("Failed to load default selection: $error");
      print(trace);
    });
    _preparationFuture = preparation;
    return preparation;
  }

  Future<void> _initializeForPage() {
    final existingInitialization = _pageInitializationFuture;
    if (existingInitialization != null) {
      return existingInitialization;
    }

    final initialization = () async {
      await prepare();
      if (_isDisposed) return;
      await updateDates();
    }();
    _pageInitializationFuture = initialization;
    return initialization;
  }

  void _buildYearsArray() {
    for (var i = 2017; i < DateTime.now().year + 3; i++) {
      _years.add(i.toString());
    }
  }

  /// Shows what is saved, then completes once the source answered or failed.
  Future<void> updateDates() async {
    _cancelBackgroundWork();
    await _updateMutex.acquireAndCancelOther();

    if (_isDisposed) {
      _updateMutex.release();
      return;
    }

    _cancelBackgroundWork();
    var refreshLaterWindows = false;
    try {
      _isLoading = true;
      notifyIfMounted("isLoading");

      if (_useDhMineForDates) {
        await _doUpdateDates();
      } else {
        refreshLaterWindows = await _doUpdateRaplaEvents();
      }
    } on OperationCancelledException {
      // A newer update took over and reports its own outcome.
    } catch (error, trace) {
      _setUpdateFailed(true);
      await AppDiagnostics.instance.reportCaughtException(
        error,
        trace,
        message: 'Dates refresh failed',
        tags: {'feature': 'date_management'},
      );
    } finally {
      _hasLoadedDates = true;
      _isLoading = false;
      _updateMutex.release();
      notifyIfMounted("isLoading");
    }
    if (refreshLaterWindows) {
      unawaited(_refreshLaterRaplaWindows());
    }
  }

  void _setUpdateFailed(bool failed) {
    if (_updateFailed == failed) return;
    _updateFailed = failed;
    notifyIfMounted("updateFailed");
  }

  void _changeDateSource(bool useDhMine) {
    if (_isDisposed || useDhMine == _useDhMineForDates) return;
    _useDhMineForDates = useDhMine;
    notifyIfMounted("useDhMineForDates");
    notifyIfMounted("bothSourcesUnconfigured");
    unawaited(updateDates());
  }

  Future<void> _doUpdateDates() async {
    var cachedDateEntries = await _readCachedDateEntries();
    if (_isDisposed) return;
    _updateMutex.token.throwIfCancelled();
    _setAllDates(cachedDateEntries);

    // The profile fixture deliberately measures rendering of a realistic local
    // cache.  It must not turn a device/network hiccup into a UI benchmark.
    var loadedDateEntries = isPerformanceFixtureMode
        ? null
        : await _readUpdatedDateEntries();
    if (_isDisposed) return;
    _updateMutex.token.throwIfCancelled();

    if (loadedDateEntries != null) {
      _setAllDates(loadedDateEntries);
    }

    // In fixture mode the remote fetch is deliberately skipped, so a null
    // result does not indicate a failure.  The cached data rendered above is
    // the successful state the harness intends to measure.
    _setUpdateFailed(loadedDateEntries == null && !isPerformanceFixtureMode);
  }

  /// Returns whether the source answered, so later windows are worth asking for.
  Future<bool> _doUpdateRaplaEvents() async {
    final token = _updateMutex.token;
    _resetRaplaPaging();
    await _applyCachedRaplaWindows();
    if (_isDisposed) return false;
    token.throwIfCancelled();

    final configured = await _hasTimetable();
    if (_isDisposed) return false;
    _raplaUrlValid = configured;
    notifyIfMounted("raplaUrlValid");
    notifyIfMounted("bothSourcesUnconfigured");
    if (!configured) {
      _setUpdateFailed(false);
      return false;
    }

    final cached = await _loadRaplaWindow(
      _nextRaplaWindow ??= _raplaWindowFrom(_today()),
      token,
      advanceWindow: true,
      refresh: false,
    );
    if (_isDisposed) return false;
    token.throwIfCancelled();
    if (cached != null) _setImportantEvents(cached);

    final refreshed =
        isPerformanceFixtureMode ||
        await _refreshRaplaWindow(_raplaWindowFrom(_today()), token);
    if (_isDisposed) return false;
    token.throwIfCancelled();

    _setUpdateFailed(!refreshed);
    if (!refreshed) return false;
    await _prefetchRaplaUntilFilled(token);
    return !isPerformanceFixtureMode;
  }

  /// Events beyond the first window are already on screen from the cache, so
  /// the student does not wait for them.
  Future<void> _refreshLaterRaplaWindows() async {
    final token = _laterWindowsToken = CancellationToken();
    final start = _today();
    final end = _clampToRaplaLimit(_cachedRaplaWindowEnd ?? start);
    try {
      for (final window in _raplaWindowsBetween(start, end)) {
        if (_isDisposed || token.isCancelled()) return;
        if (!await _refreshRaplaWindow(window, token)) return;
      }
    } on OperationCancelledException {
      return;
    } catch (error, trace) {
      await AppDiagnostics.instance.reportCaughtException(
        error,
        trace,
        message: 'Rapla important-events window refresh failed',
        tags: {'feature': 'date_management'},
      );
    }
  }

  Future<void> _prefetchRaplaUntilFilled(CancellationToken token) async {
    for (var i = 0; i < 3; i++) {
      if (!_hasMoreRaplaPages || _nextRaplaPageFailed) return;
      if (importantEventSections.isNotEmpty) return;
      if (_isDisposed || token.isCancelled()) return;

      await loadNextRaplaPage(bypassCooldown: true);
    }
  }

  Future<List<DateEntry>?> _readUpdatedDateEntries() async {
    try {
      var loadedDateEntries = await _dateEntryProvider.getDateEntries(
        dateSearchParameters,
        _updateMutex.token,
      );
      return loadedDateEntries;
    } on OperationCancelledException {
    } on ServiceRequestFailed {}

    return null;
  }

  Future<List<DateEntry>> _readCachedDateEntries() async {
    var cachedDateEntries = await _dateEntryProvider.getCachedDateEntries(
      dateSearchParameters,
    );
    return cachedDateEntries;
  }

  void _setAllDates(List<DateEntry> dateEntries) {
    _allDates = dateEntries;
    _dateEntriesKeyIndex++;

    notifyIfMounted("allDates");
  }

  void _setImportantEvents(List<ImportantEvent> events, {bool notify = true}) {
    _importantEvents = events;
    _updateLastNonHolidayEventEnd(events);
    _setImportantEventSections(notify: notify);
    if (notify) {
      notifyIfMounted("importantEvents");
    }
  }

  void _replaceImportantEvents(DateRange window, List<ImportantEvent> events) {
    var trimmed = _importantEvents
        .where((event) {
          var endsBefore =
              event.end.isBefore(window.start) ||
              event.end.isAtSameMomentAs(window.start);
          var startsAfter =
              event.start.isAfter(window.end) ||
              event.start.isAtSameMomentAs(window.end);
          return endsBefore || startsAfter;
        })
        .toList(growable: false);
    _setImportantEvents(_mergeImportantEvents(trimmed, events));
  }

  List<ImportantEvent> _mergeImportantEvents(
    List<ImportantEvent> existing,
    List<ImportantEvent> incoming,
  ) {
    final seenKeys = <Object>{};
    return [
      for (final event in [...existing, ...incoming])
        if (seenKeys.add(_importantEventKey(event))) event,
    ]..sort((a, b) => a.start.compareTo(b.start));
  }

  void _setImportantEventSections({bool notify = true}) {
    _importantEventSections = _importantEventOrganizer.buildSections(
      _importantEvents,
    );
    if (notify) {
      notifyIfMounted("importantEventSections");
    }
  }

  void setShowPassedDates(bool value) {
    _showPassedDates = value;
    notifyIfMounted("showPassedDates");

    if (!_useDhMineForDates) {
      return;
    }

    updateDates();
  }

  void setShowFutureDates(bool value) {
    _showFutureDates = value;
    notifyIfMounted("showFutureDates");

    if (!_useDhMineForDates) {
      return;
    }

    updateDates();
  }

  void setCurrentDateDatabase(DateDatabase database) {
    _currentDateDatabase = database;
    notifyIfMounted("currentDateDatabase");

    _preferencesProvider.setLastViewedDateEntryDatabase(database.id);
  }

  void setCurrentSelectedYear(String year) {
    _currentSelectedYear = year;
    notifyIfMounted("currentSelectedYear");

    _preferencesProvider.setLastViewedDateEntryYear(year);
  }

  Future<void> _loadDefaultSelection() async {
    _useDhMineForDates = await _preferencesProvider.getUseDhMineForDates();
    if (_isDisposed) return;
    notifyIfMounted("useDhMineForDates");
    notifyIfMounted("bothSourcesUnconfigured");

    var database = await _preferencesProvider.getLastViewedDateEntryDatabase();
    if (_isDisposed) return;

    bool didSetDatabase = false;
    for (var db in allDateDatabases) {
      if (db.id == database) {
        setCurrentDateDatabase(db);
        didSetDatabase = true;
      }
    }

    if (!didSetDatabase) {
      setCurrentDateDatabase(allDateDatabases[0]);
    }

    var year = await _preferencesProvider.getLastViewedDateEntryYear();
    if (_isDisposed) return;
    if (years.contains(year)) {
      setCurrentSelectedYear(year);
    } else {
      setCurrentSelectedYear(_currentSelectedYear);
    }
  }

  DateTime _today() => toStartOfDay(DateTime.now());

  DateRange _raplaWindowFrom(DateTime start) =>
      (start: start, end: _addMonths(start, 3));

  /// Consecutive Rapla windows from [start] that begin before [end].
  Iterable<DateRange> _raplaWindowsBetween(DateTime start, DateTime end) sync* {
    var window = _raplaWindowFrom(start);
    while (window.start.isBefore(end)) {
      yield window;
      window = _raplaWindowFrom(window.end);
    }
  }

  DateTime _maxRaplaEndDate() {
    var now = DateTime.now();
    var maxEnd = DateTime(
      now.year + 3,
      now.month,
      now.day,
      now.hour,
      now.minute,
      now.second,
    );

    if (_lastNonHolidayEventEnd == null) {
      return maxEnd;
    }

    var nonHolidayCutoff = addDays(toStartOfDay(_lastNonHolidayEventEnd!), 365);

    return nonHolidayCutoff.isBefore(maxEnd) ? nonHolidayCutoff : maxEnd;
  }

  DateTime _clampToRaplaLimit(DateTime end) {
    final maxEnd = _maxRaplaEndDate();
    return end.isAfter(maxEnd) ? maxEnd : end;
  }

  void _endRaplaPaging() {
    _hasMoreRaplaPages = false;
    notifyIfMounted("hasMoreRaplaPages");
  }

  void _updateLastNonHolidayEventEnd(List<ImportantEvent> events) {
    DateTime? lastEnd;
    for (var event in events) {
      if (event.type == ScheduleEntryType.PublicHoliday) {
        continue;
      }
      if (lastEnd == null || event.end.isAfter(lastEnd)) {
        lastEnd = event.end;
      }
    }

    _lastNonHolidayEventEnd = lastEnd;
    _syncRaplaPagingLimit();
  }

  void _syncRaplaPagingLimit() {
    final next = _nextRaplaWindow;
    if (!_hasMoreRaplaPages || next == null) return;
    if (!next.start.isBefore(_maxRaplaEndDate())) _endRaplaPaging();
  }

  void _resetRaplaPaging() {
    _nextRaplaWindow = _raplaWindowFrom(_today());
    _nextRaplaPageFailed = false;
    _isLoadingNextRaplaPage = false;
    _cachedRaplaWindowEnd = null;
    _raplaWindowFetchedAt.clear();
    _hasMoreRaplaPages = true;
    _lastRaplaPageRequestAt = null;
    _lastNonHolidayEventEnd = null;
    notifyIfMounted("hasMoreRaplaPages");
  }

  Future<void> loadNextRaplaPage({bool bypassCooldown = false}) async {
    if (_useDhMineForDates) return;
    if (_isLoadingNextRaplaPage) return;
    if (!_hasMoreRaplaPages) return;
    // The source just failed; Retry on that notice starts over from the top.
    if (_updateFailed) return;

    var now = DateTime.now();
    if (!bypassCooldown &&
        _lastRaplaPageRequestAt != null &&
        now.difference(_lastRaplaPageRequestAt!) < _raplaPageCooldown) {
      return;
    }
    _lastRaplaPageRequestAt = now;
    var window = _nextRaplaWindow ??= _raplaWindowFrom(_today());
    var maxEnd = _maxRaplaEndDate();
    if (!window.start.isBefore(maxEnd)) {
      _endRaplaPaging();
      return;
    }

    final token = _pageToken = CancellationToken();
    _isLoadingNextRaplaPage = true;
    _nextRaplaPageFailed = false;
    notifyIfMounted("isLoadingNextRaplaPage");
    notifyIfMounted("nextRaplaPageFailed");

    try {
      var beforeCount = importantEvents.length;
      DateRange windowToLoad = window.end.isAfter(maxEnd)
          ? (start: window.start, end: maxEnd)
          : window;
      var loaded = await _loadRaplaWindow(
        windowToLoad,
        token,
        advanceWindow: true,
        refresh: !isPerformanceFixtureMode,
      );
      if (_isDisposed || token.isCancelled()) return;
      if (loaded == null) {
        _nextRaplaPageFailed = true;
        if (bypassCooldown) {
          _lastRaplaPageRequestAt = null;
        }
        notifyIfMounted("nextRaplaPageFailed");
      } else if (importantEvents.length == beforeCount &&
          !windowToLoad.end.isBefore(_maxRaplaEndDate())) {
        _endRaplaPaging();
      }
    } finally {
      if (!token.isCancelled()) {
        _isLoadingNextRaplaPage = false;
        notifyIfMounted("isLoadingNextRaplaPage");
      }
    }
  }

  Future<List<ImportantEvent>> _readCachedRaplaWindow(DateRange window) {
    return _raplaImportantEventsProvider.getCachedImportantEvents(
      toStartOfDay(window.start),
      _raplaQueryEnd(window),
    );
  }

  DateTime _raplaQueryEnd(DateRange window) =>
      toStartOfDay(window.end).add(const Duration(days: 1));

  Future<List<ImportantEvent>?> _loadRaplaWindow(
    DateRange window,
    CancellationToken token, {
    required bool advanceWindow,
    required bool refresh,
    bool notify = true,
  }) async {
    try {
      var cached = await _readCachedRaplaWindow(window);
      token.throwIfCancelled();
      if (cached.isNotEmpty) {
        _setImportantEvents(
          _mergeImportantEvents(_importantEvents, cached),
          notify: notify,
        );
      }

      if (refresh && !await _refreshRaplaWindow(window, token)) return null;

      if (advanceWindow) {
        var next = _raplaWindowFrom(window.end);
        if (next.start.isBefore(_maxRaplaEndDate())) {
          _nextRaplaWindow = next;
        } else {
          _endRaplaPaging();
        }
      }

      await _recordRaplaWindowEnd(window);

      return importantEvents;
    } on OperationCancelledException {
      return null;
    } on ScheduleQueryFailedException {
      return null;
    }
  }

  /// Returns whether [window] is up to date.
  Future<bool> _refreshRaplaWindow(
    DateRange window,
    CancellationToken token,
  ) async {
    if (!isRaplaWindowFetchStale(
      _raplaWindowFetchedAt[window],
      DateTime.now(),
    )) {
      return true;
    }

    var updated = await _raplaImportantEventsProvider.refreshImportantEvents(
      toStartOfDay(window.start),
      _raplaQueryEnd(window),
      token,
    );

    token.throwIfCancelled();
    if (_isDisposed || updated == null) return false;

    final events = await _readCachedRaplaWindow(window);
    token.throwIfCancelled();
    _replaceImportantEvents(window, events);
    if (!updated.isComplete) return false;
    _raplaWindowFetchedAt[window] = DateTime.now();
    return true;
  }

  Future<void> _recordRaplaWindowEnd(DateRange window) async {
    var currentEnd = DateTime.tryParse(
      await _preferencesProvider.getRaplaImportantEventsWindowEnd() ?? '',
    );
    var clampedEnd = _clampToRaplaLimit(window.end);

    if (currentEnd == null || clampedEnd.isAfter(currentEnd)) {
      await _preferencesProvider.setRaplaImportantEventsWindowEnd(
        clampedEnd.toIso8601String(),
      );
      _cachedRaplaWindowEnd = clampedEnd;
    }
  }

  Future<void> _applyCachedRaplaWindows() async {
    var cachedEnd = DateTime.tryParse(
      await _preferencesProvider.getRaplaImportantEventsWindowEnd() ?? '',
    );
    if (_isDisposed || cachedEnd == null) return;

    var start = _today();
    var maxEnd = _maxRaplaEndDate();
    var end = cachedEnd.isAfter(start) ? cachedEnd : start;
    if (end.isAfter(maxEnd)) {
      end = maxEnd;
    }
    _cachedRaplaWindowEnd = end;

    var lastWindowEnd = start;
    var didChangeEvents = false;
    for (final window in _raplaWindowsBetween(start, end)) {
      final beforeCount = _importantEvents.length;
      final loadedEvents = await _loadRaplaWindow(
        window,
        _updateMutex.token,
        advanceWindow: false,
        refresh: false,
        notify: false,
      );
      if (_isDisposed) return;
      if (loadedEvents != null && _importantEvents.length != beforeCount) {
        didChangeEvents = true;
        lastWindowEnd = window.end;
      }
    }

    if (didChangeEvents) {
      _setImportantEventSections();
      notifyIfMounted("importantEvents");
    }

    var next = _nextRaplaWindow = _raplaWindowFrom(lastWindowEnd);
    if (!next.start.isBefore(maxEnd)) {
      _endRaplaPaging();
    }
  }

  DateTime _addMonths(DateTime dateTime, int monthsToAdd) {
    var monthIndex = dateTime.month - 1 + monthsToAdd;
    var targetYear = dateTime.year + (monthIndex ~/ 12);
    var targetMonth = (monthIndex % 12) + 1;
    if (targetMonth <= 0) {
      targetYear -= 1;
      targetMonth += 12;
    }
    var lastDayOfTargetMonth = DateTime(targetYear, targetMonth + 1, 0).day;
    var targetDay = dateTime.day < lastDayOfTargetMonth
        ? dateTime.day
        : lastDayOfTargetMonth;

    return DateTime(
      targetYear,
      targetMonth,
      targetDay,
      dateTime.hour,
      dateTime.minute,
      dateTime.second,
    );
  }

  @override
  void dispose() {
    timetableSourceProvider.removeDidChangeScheduleSourceCallback(
      _timetableChanged,
    );
    _isDisposed = true;
    unawaited(_dateSourceSubscription.cancel());
    _updateMutex.cancel();
    _cancelBackgroundWork();
    super.dispose();
  }
}
