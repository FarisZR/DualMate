---
module: Developer Experience
date: 2026-07-02
problem_type: developer_experience
component: development_workflow
symptoms:
  - "Manual onboarding required on every fresh debug install"
  - "No way to re-trigger onboarding from inside a debug build"
root_cause: missing_tooling
resolution_type: feature
severity: low
tags: [developer-options, onboarding, dart-define, debug-mode, testing]
---

# Skip/Replay Onboarding for Debug Builds

## Problem
Testing required walking through the full onboarding on every fresh install, and once completed there was no in-app way to re-trigger the onboarding flow to verify changes to it.

## Solution

### Feature 1: Skip onboarding + seed settings via `flutter run` (`--dart-define`)

Added `DebugStartupOverrides` (`lib/common/appstart/debug_startup_overrides.dart`) which reads compile-time defines and writes them into the persisted preferences during startup, **before** `RootViewModel.loadFromPreferences()` runs (so onboarding is already marked complete when the root view model decides the initial route).

Supported defines (debug builds only):

| Define | Example | Effect |
| --- | --- | --- |
| `SKIP_ONBOARDING` | `true` | Marks first start as completed. |
| `SCHEDULE_SOURCE` | `rapla` | Sets source type (`rapla`/`dualis`/`ical`/`none`). |
| `RAPLA_URL` | `https://rapla...` | Persists Rapla URL; infers source `rapla` unless `SCHEDULE_SOURCE` is set. |
| `ICAL_URL` | `https://...ics` | Persists iCal URL; infers source `ical`. |
| `CANTEEN_LOCATION_ID` | `karlsruhe_erzbergerstrasse` | Persists canteen location (must be a supported id). |

Example:

```sh
flutter run -d <device> \
  --dart-define=SKIP_ONBOARDING=true \
  --dart-define=SCHEDULE_SOURCE=rapla \
  --dart-define=RAPLA_URL=https://rapla.dhbw.de/... \
  --dart-define=CANTEEN_LOCATION_ID=karlsruhe_erzbergerstrasse
```

The whole path is guarded by `kDebugMode` so it is a no-op in release builds.

### Feature 2: Replay onboarding from Developer Options

Added a "Replay onboarding" tile under **Settings → Developer options** (debug builds only). Tapping it clears cached schedule entries and query information (via `ScheduleSourceProvider.clearScheduleCache()`), persists `IsFirstStart = true`, and navigates to the onboarding route via `pushNamedAndRemoveUntil`, so finishing the flow lands cleanly back on `main`.

The cache clear is necessary because the onboarding save path is deferred for fresh installs (`clearCachedEntries: false, setupSource: false`), which would otherwise leave stale entries from the prior configuration.

`OnboardingViewModel.finishOnboarding()` now calls `ScheduleSourceProvider.setupScheduleSource()` after all step saves complete, so the in-memory source is rebuilt from the just-saved preferences immediately — both for first-run and replay. Without this, a replay on an already-initialized app would leave the source stale because the root deferred init (`_onOnboardingStateChanged`) bails once `_backgroundInitStarted` is true.

### Update (2026-11-29)

The timetable lives in SQLite, so preference writes no longer configure it.
`DebugStartupOverrides.apply` now takes the `ScheduleSourceProvider` and calls
`setupForRapla`, `setupForIcal`, `setupForDualis` or `setupWithoutSchedule`.
`finishOnboarding()` applies the selected source: Rapla and iCal steps save it
themselves, Dualis calls `setupForDualis()` after the credentials are stored,
and None calls `setupWithoutSchedule()`. Before this, choosing Dualis or None
during onboarding left the previous timetable in place. The `setupForRapla`
flags `clearCachedEntries` and `setupSource` are gone.

## Why This Works
- `--dart-define` values are compile-time constants (`String.fromEnvironment`/`bool.fromEnvironment`), so they are free at runtime when unset and never ship to release.
- The override runs after service injection (so `PreferencesProvider` exists) but before preferences are read by the view model.
- The replay button reuses the existing onboarding route/finish handler, so no duplicated navigation logic.
- The replay clears the schedule cache so the deferred onboarding save path does not leave stale data behind.
- `finishOnboarding()` explicitly re-syncs the schedule source after saves, so the source is always current regardless of whether the root deferred init already ran.

## Tests
- `test/common/appstart/debug_startup_overrides_test.dart`
- `test/schedule/business/schedule_source_provider_test.dart`
- `test/ui/onboarding/onboarding_finish_source_resync_test.dart`
- `test/ui/settings/settings_developer_replay_onboarding_test.dart`

## Related Docs
- `docs/solutions/developer-experience/developer-options-and-overlay-20260207.md`
