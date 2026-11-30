# Untangle DualMate persistence

This refactor covers the database, foreground and background refresh, Android
widgets, source setup, and their tests. The initial audit started at v2 commit
7e7da91. The timetable review and tests also cover the Hide and Undo paths
added in ff4314a, the checkout used for final verification.

## Decision log

- Give the SQLite connection one opening path, share in-progress opens and make
  upgrade tests run the same migration callbacks as the installed app.
  - `lib/common/data/database_access.dart:13` caches only after opening.
  - `lib/common/data/database_access.dart:106` mutates SQL bindings and silently
    substitutes an empty string for null. No live call site needs that policy.
  - `lib/common/data/database_access.dart:93,140` and
    `lib/schedule/data/schedule_query_information_repository.dart:11` expose
    unused counting and aggregate operations.
  - `test/schedule/data/timetable_repository_test.dart:43` replayed selected
    scripts itself and missed the deployed open and version 7 upgrade.
- Let the schedule storage own the saved window and its query timestamp
  together. Return the previous snapshot from the same transaction. Make
  timetable configuration and previews visible in one commit.
  - `lib/schedule/business/schedule_provider.dart:229` chooses between two
    write sequences. With the configured production repository, the previous
    rows and coverage come from independent reads before its write transaction.
  - `lib/schedule/data/timetable_repository.dart:38` deletes contained entries
    while schedule sources return intersecting entries. Spanning entries survive
    and may duplicate across refreshes. Use the same half-open intersection
    for cached window reads and replacement.
  - `lib/schedule/business/schedule_source_provider.dart:373` clears schedule
    rows and query coverage separately. Clearing must also reject writes from
    an already-running refresh.
  - `lib/schedule/ui/customization/timetable_customization_view_model.dart:169`
    commits configuration, writes preview rows individually and sends the
    source-changed event again. Seed rows belong inside the configuration
    transaction and do not establish authoritative query coverage.
  - `lib/schedule/business/schedule_provider.dart:94,399` caches filtered
    snapshots under date-only keys and leaves stale intersecting windows.
    Key by exact instants and reject late population after invalidation.
  - The newly pulled hide-class and undo callbacks update one source under the
    configuration mutex. Publish the new configuration before releasing the
    mutex so refresh and UI readers see the same state. Reload the visible
    week from SQLite so online refresh is unnecessary for Hide or Undo.
  - A response that could not read a whole week, month or page
    (`ParseError.missingRange`) keeps the previous rows and query timestamp.
    A single unreadable event still saves the rest of the window; otherwise
    one persistently bad Rapla cell would freeze that window forever.
  - The legacy preferences mirror runs after SQLite commits. Report a mirror
    failure without rolling back secure credentials for the committed source.
  - The obsolete global filter page and its cached view model had no live
    route. Remove them and keep the old table for upgrades. The Dates source
    chooser routes “None” through the SQLite configuration commit.
  - Keep the pre-configuration migration, per-source module choices, refresh
    cancellation, and background-only change notification policy.
- Make canteen selection and its cached rows change in the same transaction.
  Obtain the location and its revision together and require that revision when
  replacing a week. Use one shared foreground and prefetch refresh path.
  - `lib/canteen/business/canteen_provider.dart:45,54,223` reads a selected
    location, a marker in a separate preference and mutable isolate state.
    An old response can write meals after a selection change, including after a
    switch away and back. Android reads the same meal table directly.
  - `lib/canteen/business/canteen_provider.dart:154,198` duplicates non-atomic
    delete and insert. Prefetch operates outside the foreground in-flight map
    and deliberately swallows failure.
  - Import the selected location and cache marker on demand. A matching marker
    preserves the offline menu. Markerless rows historically came from Karlsruhe.
    Keep the native meal table and column names readable throughout.
  - Meal reads always carry the selection revision. The revision-free reads,
    `saveMeals`, `clearMeals` and `queryMealsForDay` were only used by tests and
    the cold-navigation fixture, which now seeds through `replaceWeek`.
- Replace a Dates feed as one full database/year snapshot.
  - `lib/date_management/business/date_entry_provider.dart:62` deletes the
    previous feed before saving it. A partial remote response requested by a
    future-only presentation flag also replaces historical data.
  - `lib/date_management/data/date_entry_repository.dart:23` exposes an
    unused interval query. Keep the current inclusive past/future behavior.
- Make the Android widget database contract explicit in the read-only adapter.
  - `android/app/src/main/kotlin/com/fariszr/dualmate/database/CanteenProvider.kt:77`
    and `ScheduleProvider.kt:100` repeat the path search and failed open policy.
    Try the app database first, keep both legacy fallbacks, and distinguish
    failed reads from empty results so widgets can retain the last good display.
  - Native readers and factories use today's fixed UTC offset for other days.
    Apply the relevant zone rules and preserve both instants in the repeated
    hour for widget status and alarms.
  - `ExtApplication.kt:17` does an unused query for a fixed date on every process
    start. Git traces it to the original widget proof of concept.
  - The Android widget bridge aliases two methods to the same broadcast. Send
    the update once and resolve widget classes from the source namespace so the
    local-release package works as well.
- Clear class reminder rules and the scheduled-notification manifest in one
  SQLite transaction while keeping the controller's platform alarm order.
  - `lib/schedule/reminders/class_reminder_repository.dart:190,208` previously
    performed the two deletes independently.

- Make the SQLite timetable configuration the only one. `TimetableRepository`
  is required by `ScheduleProvider`, `ScheduleSourceProvider` and
  `ScheduleFilter`, and every source choice goes through
  `ScheduleSourceProvider`.
  - `ScheduleProvider`, `ScheduleSourceProvider`, `ScheduleFilter`, the
    reminder controller, the Dates view model and the important-events
    provider each had a `timetables == null` branch. Production always
    injects the repository, so a second write path, a contained-only window
    delete and the preference-based source setup ran only in tests.
  - `ScheduleFilterRepository`, the legacy `ScheduleEntryRepository` writes,
    `ScheduleQueryInformationRepository` save/delete and
    `DatabaseAccess.insert/insertBatch/update` had no production caller left.
  - `TimetableRepository.save` mirrored the primary source into preferences,
    and swallowed mirror failures. The source dialog, the URL dialogs, the
    grades logout and the debug overrides read or wrote that mirror. Onboarding
    wrote only the preference, so choosing Dualis or None kept the previous
    timetable. Each reader now asks `ScheduleSourceProvider`.
    `finishOnboarding()` applies Dualis and None. The Rapla step no longer
    needs `setupForRapla` flags. Preferences are read only to migrate a
    pre-v7 install.
  - Rapla reports one `ParseError` per unreadable event. Blocking every save
    on any error froze a window for as long as one bad event stayed in it.
    `ParseError.missingRange` marks a whole week, month or page; only that
    keeps the previous rows.
  - `ScheduleProvider` clears its in-memory windows on its own source-change
    subscription. The injector callback and two explicit invalidations
    expressed the same rule in three places.
  - `_coarseSourceType` swallowed exceptions that only test fakes could
    raise.
  - Removed dead members: `warmScheduleCache`, `filterSchedule`, the
    persisted-schedule callbacks, `currentRevision`,
    `ClassReminderRepository.hasAnyRules/loadRulesForTitle`, and the
    canteen reads without a revision.

- Read the timetable configuration through `ScheduleSourceProvider.loadTimetables()`.
  The repository is private to the provider, and readers no longer depend on
  whether `setupScheduleSource()` has run yet.
  - `study_grades_view_model.dart` checked the in-memory list before setup.
    It could delete the credentials of a Dualis timetable when the app was
    opened from the canteen widget.
  - The source dialog and the URL dialogs showed "None" and empty URLs
    before setup.
  - `class_reminder_controller.dart` and `date_management_view_model.dart`
    reached through the provider into the repository.
- Replace the primary timetable in one locked step. Persist only when its
  identity changes, keep an existing configuration that matches, and set up the
  source afterwards.
  - Every `setupFor*` call wiped all schedule rows, even when the URL hadn't
    changed. The debug overrides repeated that on every launch.
  - Promoting an additional timetable to primary reset its module choices.
  - `clearScheduleCache()` didn't notify anyone. The settings page invalidated
    the schedule cache by hand, and `_clearEntryCache` special-cased
    `revision - 1`.
  - `ClassReminderController.clearForSourceChange` repeated the cleanup that
    `_sourceChanged` already does for removed sources.
  - `'none'` was written out in eight places. It is now
    `ScheduleSourceIdentity.none`.
- Store the whole date entry. Database version 9 adds `endDate` and `room` to
  `DateEntries`. Cached and fresh dates share one filter and one sort.
  - The cache dropped each entry's end time and room. Offline, an event that
    was still running appeared under past dates, and rooms were missing.
  - `queryDateEntriesAfter` and `queryDateEntriesBefore` used different
    bounds from the filter applied to fresh results.
- `DatabaseAccess.queryRows` takes only the options that callers pass. The
  `zone` parameters in `WidgetTime.kt`, which nothing passed, are gone.

## Other audit findings and retained requirements

- Native persisted timetable visibility duplicates Dart's selection predicate.
  Dart also filters schedules still in memory. Retain legacy rows and deliberate
  native interval behavior until both readers have a shared persisted contract.
- Onboarding still couples route strings, back history and page ownership.
  That is navigation, not persistence.
- Kept on purpose after review:
  - `ScheduleProvider` clears its windows on every source-change callback,
    as the injector did before. The first setup of a session changes the
    revision anyway, so comparing revisions would not save the cold-start
    re-read.
  - `sourceGeneration` and the persisted revision both stay. The generation
    also orders reminder work and performance-fixture swaps within one
    isolate.
  - Rows with an empty `sourceIdentity` still fall back to the first
    timetable. Only the performance fixture source and tests produce them,
    and pre-v6 rows can still exist before the migration runs.
  - `ScheduleNowWidget` schedules its next update for midnight when the read
    fails. Changing that needs a retry policy, which is a product decision.
  - Callers still refresh widgets after a timetable change themselves.
    Subscribing widgets to source changes would add a widget refresh to every
    cold start.
- Schedule UI owns multiple caches, a temporary week lock for widget intents
  and foreground freshness retries. Their timing is covered by dedicated startup
  and navigation tests and they sit beyond the database contract.
- Dates uses generic HTTP transport from Dualis, and multiple parsers share
  Dualis-namespaced generic DOM/error primitives. These are separate from
  SQLite ownership. Date feed location/room decoding requires its own upstream
  contract check if changed.
- Preserve best-effort remote prefetch, offline reads during external outages,
  widget refresh retries and database compatibility with pre-v7 installations.
