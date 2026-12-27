# Schedule, Dates and stored data

## Sources

- The timetable can combine Rapla and iCal calendars. Dualis can only be the main timetable.
- The configuration lives in SQLite and changes go through `ScheduleSourceProvider`. Old preferences are only read to migrate installs from before database version 7.
- The main timetable includes new modules automatically. Additional ones show only the modules the student picked, matched by exact title. `ScheduleRenameReconciler` follows renamed classes so they don't disappear.
- `CombinedScheduleSource` queries each source on its own. If one fails, the others are updated and the failed one keeps its cached classes.

## Refreshing

- Show cached data first, then refresh. Navigation never waits for the network.
- A week or Dates window counts as fresh for 30 minutes, tracked per date range. A week that was never fetched loads at once. An empty week that was fetched is simply empty.
- Results from an old source, an old configuration revision or a week the student already left must not change what is shown.
- A failed or incomplete visible week retries with growing pauses while Schedule is open.
- The background job runs every 4 hours and covers two weeks from Monday of this week.
- **Never save an incomplete result.** It would delete classes. A Rapla month page may cover only its own month, and an iCal file must be closed properly. Show what could be read and keep the cache.

## Parsing

- Parse in an isolate. The schedule isolate needs `RaplaHttpOverrides` too. It adds the HARICA and Certum root certificates that older phones lack. Without them Rapla, Dualis or the Karlsruhe canteen can't be reached.
- Rapla pages come with or without tooltips. With a tooltip, its type wins. Without one, the type comes from the background colour in `rapla_parsing_utils.dart`.
- Rapla links use `?page=calendar` or, on the new Karlsruhe host, the `/rapla/calendar` path.
- Dates and weeks are calendar days, not 24-hour steps. Use `addDays`, `toStartOfWeek` and `calendarDayKey`. `Duration(days: n)` is off by an hour when the clocks change.
- iCal events repeat on the clock of their own time zone.

## Dates

- Dates reads the same cached entries as Schedule and shows exams, exam weeks, holidays and special events. DHmine dates are an alternative in Settings.
- It loads three months at a time while scrolling, and stops when nothing new comes in.
- Exams are never merged with each other. Other events with the same title on consecutive days become one range.
- Don't hide events based on guessed theory or practice phases. A window can start mid-semester, and current exams disappeared that way.

## Notifications and reminders

- Only the background refresh may notify about changes, only for the next 14 days, and only if the app wasn't in use during the last 5 minutes.
- Marker events (exam weeks, start of a theory phase, holidays) never notify. The rule exists in `ScheduleMarkerEvent` and in Kotlin for the widget. Change both.
- Class reminders are stored apart from the timetable, so they survive a refresh. They see hidden classes too, and hiding a class asks what to do with its reminder.
- Reminders use negative notification ids and other notifications positive ones, so they can't replace each other.
- Permission state is unknown until Android answers. Don't show a warning or cancel alarms before that.
- `callbackDispatcher` must keep its name and file. Installed apps have scheduled jobs that point to it.

## Database

- The app, the background job and the widgets open the same database at the same time. It uses WAL and a 5 second busy timeout. The widgets open it read-only.
- Replace data that belongs together in one transaction.
- Migrations have to cope with columns that already exist, because someone may have gone back to an older version in between.

## Dualis

- Schedule and grades have separate sessions. One operation keeps the same scraper from start to finish.
- Clear loading states in `finally` and notify afterwards, or a failed request leaves the placeholder on screen.
- Google Play reviewers use a demo account with local data. See `FakeAccountDualisScraperDecorator`.

## View models

- After an `await`, use `notifyIfMounted`. Cancel timers in `dispose`.
- Don't notify in a constructor or while building.
- Read providers in `didChangeDependencies`, not from a timer. `mounted` doesn't make a late lookup safe.
- Services for background work and notifications register after the first frame. A page may open before they exist.

## iOS timetable, refresh and alerts

The weekly timetable reads its day range and hours from `WeeklyScheduleViewModel`. Start with Monday to Friday, extend through the last weekend class, and widen the 07:00 to 17:00 time range to fit classes. Both platforms use `ScheduleEntryAlignmentAlgorithm` for overlapping classes. On iOS markers appear above the time grid.

The system grants background refresh time opportunistically. DualMate requests a refresh after four hours and runs the shared schedule and canteen tasks when iOS grants time. The task reports failure to iOS if either update fails. A student who disables Background App Refresh can still pull to refresh.

Class reminders use the same rules and notification IDs as Android. iOS asks for notification access on the first opt-in. Change alerts and evening previews start off. Reserve seven of the 64 pending iOS notification slots for evening previews from the filtered cache. Keep the nearest 57 class alarms across all timetables. Reconciliation fills slots as earlier alarms fire and resubmits missing requests. The OS can then deliver the 20:00 message without waking DualMate at a precise time.
