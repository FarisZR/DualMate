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
Outer vertical overscroll drives the indicator's position, scale, and shape
progress below the weekday labels while dragging, then hands off seamlessly to
continuous morphing on release. Releasing an armed pull triggers
`HapticFeedback.mediumImpact`, and refresh completion triggers
`HapticFeedback.successNotification` (Android `CONFIRM`) or
`HapticFeedback.errorNotification` (Android `REJECT`) on failure. Background
updates retain their delay without haptics, and unfetched weeks show the same
indicator immediately.

Since 23 December 2026 this lives in
`lib/common/ui/widgets/expressive_refresh.dart` and every section uses it.
`ExpressiveRefresh` covers a single list. Schedule combines `PullToRefresh` and
`RefreshLoadingIndicator` itself, because its indicator sits below the weekday
labels.

## Regression check

Cancel a short drag and verify no refresh or haptic fires. Pull down, verify the
expressive indicator tracks drag downward and back up without firing haptics
before release, release past the threshold to trigger the release haptic, hold
the provider response past the delay and check that exactly one expressive
indicator remains below the weekday labels, and complete (or fail) the request
to verify the completion haptic and indicator dismissal.
