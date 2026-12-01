# Untangle the Android dogfood fixes

The review covers PR #160 against `v2`. It includes implementation comments and test cleanup. The original audit and its device captures are the behavior record.

## Decisions

- Give the iCalendar reader ownership of feed structure, event properties, and feed-local time zones. Keep recurrence rules and their bounded expansion together. Use the same calendar URL parser for validation and transport.
  - `ical_schedule_source.dart` counted raw component delimiters and trimmed entries that `ical_parser.dart` had already filtered. The parser recognized unfolded events, while a third reader matched feed time zones using regular expressions against the raw body.
  - The parser installed a static feed-zone lookup, read it implicitly while decoding properties, then restored it. Recurrence seeds were deduplicated separately from exclusions and replacements. Time-property parsing conveyed failure through a mutable flag and could conflate an unreadable explicit value with an omitted property.
  - The recurrence budget counted candidates before checking the rendered span. A query could miss the end of a nominal-day event across DST, or report a series incomplete at a limit it had exactly met.
  - URL validation and transport had separate scheme lists. Onboarding trimmed the input before calling a validator which already trimmed it.
- Let a query result carry incomplete source coverage alongside parser diagnostics. Keep every configured source represented during aggregation, and use the entry model's equality key for deduplication.
  - `schedule_source_provider.dart` silently removed invalid additional timetables. `schedule_provider.dart` could then persist a complete result without them and treat missing rows as deletions.
  - `combined_schedule_source.dart` used a four-field nullable outcome and converted transport failures to parser errors. It repeated every field of `ScheduleEntry.equalsWithIdIgnored`. Its per-source timeout had a configurable parameter used at the default only.
- Consolidate weekly refresh publication and make the visible week's notice belong to one state.
  - `weekly_schedule_view_model.dart` set and cached the same result along separate refresh and join paths. Their exception guards differed. The model also kept an unread freshness gate, duplicate cache data and a sequence check that always selected the just-created result.
  - Separate persistent notice booleans could describe mutually exclusive states. The cached-week retry limit duplicated the number of backoff intervals. The snackbar read the URL from a separate model property after receiving a no-argument callback.
  - A delayed refresh could outlive its week, an older cache open could reschedule a newer one, and a manual refresh could join work that had already been cancelled.
- Keep each student's UI decision with the state that owns it.
  - The timetable editor looped over selected source IDs and reconstructed stored timetable fields to include all classes.
  - The canteen day rendered and keyed the filtered-empty state through duplicate checks. The provider selector equality could miss changes to the underlying availability that this state depends on. A meal details row resolved the same allergen twice.
  - The Dualis form copied constructor callbacks into long-lived state and maintained errors separately from edits and saved-credential completion. Android Back depended on an open-drawer state plus a test-only key.
  - The exact-alarm dialog knew about deferral duration and a persistence callback. Launch policy also had two entry points for deciding whether the prompt should appear.
- Assert externally visible behavior at the smallest level that can reproduce each failure.
  - Cache merge tests called a static test hook, source setup tests inspected the aggregate's map, and drawer and meal tests depended on internal widgets. Several scenarios shared extensive setup even though only their inputs differed.

## Special cases with a current requirement

- Keep half-open query ranges, date-only teaching hours, local wall clocks across DST, bounded recurrence expansion, and incomplete status when an occurrence cannot be interpreted. Those rules protect cached classes and keep supported feeds usable.
- Keep cancellation separate from an unavailable source, a timeout for a stalled additional timetable, and the original error when all sources fail. Keep the primary configuration check for the invalid-link screen.
- Keep retries for an uncached failed week, bounded retries for a populated incomplete week, and suppression while the schedule is hidden or the app is backgrounded. Keep the last known data and the notice through unsuccessful retries.
- Keep pager settlement after interrupted animations, source-generation checks, and cache-first drawing. Keep the Sunday range extension and the large-text fit rules.
- Keep separate choices for a deliberately empty timetable, an unconfigured source, a mistyped link, a filter with no matching meals, and an unavailable timetable. Keep local form validation before the Dualis request and preserve password whitespace.

## Verification

- Reviewed the iCalendar, weekly schedule, source and cache changes independently. The final focused reviews found no remaining regressions in the changes they rechecked.
- Compared Dart dependencies with the original PR tip. The parser's internal parts and the existing crash reporter used by launch policy add no local dependency cycles.
- Added regressions for missing source coverage, cancelled refreshes, the timing of a reopened week, recurrence limits, malformed calendar content, and nominal days at DST boundaries.
- The full Flutter suite passed 788 tests. The Europe/Berlin run passed 88 tests, and the offline startup fixture passed. Flutter analysis and the repository's complexity check passed.
