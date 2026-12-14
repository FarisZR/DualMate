---
title: Weekly schedule shows two indicators during pull-to-refresh
date: 2026-12-14
problem_type: ui_bug
module: Schedule
component: WeeklySchedulePage
severity: minor
tags: [flutter, material-3, schedule, refresh]
---

## Cause

Flutter displayed a circular spinner for the gesture. The same request set
`isUpdating`, which displayed a linear indicator after 220 ms. A fast response
could hide the duplication during testing.

## Fix

Use [Flutter's spinnerless refresh control](https://api.flutter.dev/flutter/material/RefreshIndicator/RefreshIndicator.noSpinner.html)
for gesture handling and a single contained shape, following Android's
[Material 3 Expressive pull-to-refresh option](https://developer.android.com/reference/kotlin/androidx/compose/material3/pulltorefresh/PullToRefreshDefaults).
Flutter signals when a pull is armed. The overlay scales in below the weekday
labels and stays visible through refresh without tracking drag distance.
Background updates retain their delay and unfetched weeks show the same indicator immediately.

## Regression check

Cancel a short drag, then pull far enough to refresh. Hold the provider response
past the delay and check that exactly one expressive indicator remains. Complete
the request and check that the indicator disappears.
