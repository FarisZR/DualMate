# DualMate

## Friction logging

- Run `npx frog list` before starting work to review known friction.
- Log papercuts and friction in tooling, documentation, APIs, tests, and project conventions as they are encountered with `npx frog log`.
- Also log anything else that slows you down, including problems with the machine, the environment or your own tools.

DualMate is an Android companion app for DHBW students. It shows their timetable, exam dates, grades and what the canteen serves.

- **Users**: students, mostly not technical. The app should be friendly, reliable and quick to use, and get out of the way.
- **Platform**: Android only. iOS is unmaintained, leave it alone unless asked.
- **Design**: Material 3, following normal Android behaviour.
- **Languages**: English and German. Every text needs both.

## Workflow

Use judgment: match the checks to the risk of the change.

- While working, run the tests for what you touched. Run the full suite once, before handing over.
- Bug fixes need a regression test. New behaviour needs tests. `test/` mirrors `lib/`.
- Look things up when an API is unfamiliar or may have changed.
- Check on a device when tests can't show the result. Do it once, at the end.
- Visual changes need screenshots in the PR. Add video only for motion.

## Performance

- Students use cheap phones. Keep parsing and database work off the UI thread, and lists lazy.
- Run the cold navigation suite once per batch of work, not per change: before a release, or after larger changes to startup, navigation, scrolling or animation.
- Start with `PERF_RUNS=1`. If it looks worse than the last release, confirm with 3 runs of each, then bisect the batch to find the cause.
- On emulators, only compare UI-thread times. Raster times need a real phone.
- Run one suite per device at a time, also across worktrees.

## Docs

Read the one for the area you are changing:

- `docs/design.md`: colours, layout, shared components
- `docs/schedule.md`: timetable, dates, reminders, database, Dualis
- `docs/canteen.md`: menus and their sources
- `docs/widgets.md`: home screen widgets
- `docs/releasing.md`: builds, releases, performance checks, crash reports

They describe how the app works now. When you change that, update them.

Don't write a document per fix or commit plans. Explain the cause and the reasoning in the PR, with the main reason in the commit message. If a line of code looks odd for a good reason, say so in a short comment next to it.

## Releases

The version is in `pubspec.yaml`, `android/app/build.gradle` and `lib/common/application_constants.dart`. Publishing a GitHub release builds the app. See `docs/releasing.md`.
